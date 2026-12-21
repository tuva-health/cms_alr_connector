/*
    One row per beneficiary and enrollment month, taken from the ALR that
    governs the month (aalr_governing_file, TUVA-110). A beneficiary the
    governing file does not list has no row for that month, even when an
    earlier or later file lists them.

    Built directly from the governing deliveries and only the months each
    delivery actually governs (rather than scanning all historical deliveries
    in aalr_history), so downstream builds of enrollment and
    provider_attribution skip superseded files completely and run in parallel
    with aalr_history.

    The Table 1-5 turnover reasons (plur_r05 .. nofnd_r06) are not carried
    here (TUVA-109). A beneficiary assigned in the governing file is never in
    that file's Table 1-5, so on these rows they could only ever be NULL; the
    performance year's latest reason stays on every row of aalr_history.
*/

with governing_deliveries as (

    select
          df.file_name
        , df.file_type
        , df.file_period
        , df.performance_year
        , df.iteration
        , df.delivery_id
        , df.alr_file_type
        , afp.report_year
        , afp.period_start_date
        , afp.period_end_date
        , afp.priority
    from (
        {{ alr_distinct_files(ref('aalr_governing_file')) }}
    ) as df
    inner join {{ ref('aalr_file_parameters') }} as afp
        on df.performance_year = cast(afp.performance_year as {{ dbt.type_string() }})
       and df.file_period = afp.file_period
       and df.alr_file_type = afp.file_type

)

, month_numbers as (

    {{ alr_month_numbers() }}

)

, governing_months as (

    select
          gd.file_name
        , gf.enroll_month
        , m.month_number
        , gd.file_type
        , gd.file_period
        , gd.performance_year
        , gd.iteration
        , gd.report_year
        , gd.period_start_date
        , gd.period_end_date
        , gd.priority
        , gd.alr_file_type
    from governing_deliveries as gd
    cross join month_numbers as m
    inner join {{ ref('aalr_governing_file') }} as gf
        on gd.file_name = gf.file_name
       and cast({{ dbt.dateadd('month', 'm.month_number - 1', 'gd.period_start_date') }} as date) = gf.enroll_month

)

, {{ aalr_enriched_beneficiaries('governing_deliveries') }}

-- Narrow key-only window guards multi-ACO uniqueness on (bene_mbi_id, enroll_month)
-- without buffering wide beneficiary rows in the sort.
, ranked_months as (

    select
          eb.bene_mbi_id
        , eb.file_name
        , gm.enroll_month
        , gm.month_number
        , row_number() over (
            partition by eb.bene_mbi_id, gm.enroll_month
            order by gm.performance_year, gm.priority, gm.iteration desc nulls last
          ) as row_number
    from enriched_beneficiaries as eb
    inner join governing_months as gm
        on eb.file_name = gm.file_name

)

select
      rm.row_number
    , rm.enroll_month
    , rm.month_number
    , {{ aalr1_enroll_flag_case('rm.month_number', 'eb') }} as enroll_flag
    , {{ aalr1_attribute_columns('eb') }}
    , eb.directory_name
    , gm.file_name
    , gm.file_type as FILE_TYPE
    , gm.file_period as FILE_PERIOD
    , gm.performance_year as PERFORMANCE_YEAR
    , gm.iteration as ITERATION
    , gm.report_year
    , gm.period_start_date
    , gm.period_end_date
    , gm.priority
    , gm.alr_file_type
    , {{ aalr_enrichment_columns('eb') }}
from ranked_months as rm
inner join enriched_beneficiaries as eb
    on rm.bene_mbi_id = eb.bene_mbi_id
   and rm.file_name = eb.file_name
inner join governing_months as gm
    on rm.file_name = gm.file_name
   and rm.enroll_month = gm.enroll_month
where rm.row_number = 1
