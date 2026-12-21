/*
    All historical non-settlement ALR rows, expanded to one row per
    beneficiary, enrollment month and Table 1-1 file.

    File metadata and parameters (aalr_file_parameters, TUVA-164) are resolved
    once per distinct file_name, excluding settlement AALRs (TUVA-113) and
    unmatched files before reading Table 1-1. Tables 1-2/1-4, 1-6, 1-9 and 1-5
    (latest turnover reason per beneficiary and performance year) are joined
    at the 1x beneficiary-delivery grain via aalr_enriched_beneficiaries
    before expanding EnrollFlag1..12, and row_number() runs over a narrow
    key-only projection before joining back the wide attributes.
*/

with delivery_parameters as (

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
        {{ alr_distinct_files(ref('stg_aalr1_assigned_beneficiaries')) }}
    ) as df
    -- aalr_file_parameters is the seed plus derived benchmark rows (TUVA-164).
    -- Unmatched files have no period to map EnrollFlags onto, so the inner join
    -- leaves them out and the alr_file_without_file_parameters test names them.
    inner join {{ ref('aalr_file_parameters') }} as afp
        on df.performance_year = cast(afp.performance_year as {{ dbt.type_string() }})
       and df.file_period = afp.file_period
       and df.alr_file_type = afp.file_type
    -- A settlement AALR never governs a month (TUVA-113) and is exposed in
    -- aalr_settlement_population instead.
    where coalesce(df.alr_file_type, '') <> 'settlement'

)

, {{ aalr_enriched_beneficiaries('delivery_parameters') }}

-- Latest beneficiary turnover reason per beneficiary and performance year.
, turnover_files as (

    select
          tf.file_name
        , tf.performance_year
        , tf.iteration
        , afp.priority
    from (
        {{ alr_distinct_files(ref('stg_aalr5_beneficiary_turnover')) }}
    ) as tf
    inner join {{ ref('aalr_file_parameters') }} as afp
        on tf.performance_year = cast(afp.performance_year as {{ dbt.type_string() }})
       and tf.file_period = afp.file_period
       and tf.alr_file_type = afp.file_type
    where coalesce(tf.alr_file_type, '') <> 'settlement'

)

, ranked_beneficiary_turnover as (

    select
          bt.bene_mbi_id
        , tf.performance_year
        , bt.plur_r05
        , bt.ab_r01
        , bt.hmo_r03
        , bt.no_us_r02
        , bt.mdm_r04
        , bt.nofnd_r06
        , row_number() over (
            partition by bt.bene_mbi_id, tf.performance_year
            order by tf.priority, tf.iteration desc nulls last
          ) as rn
    from {{ ref('stg_aalr5_beneficiary_turnover') }} as bt
    inner join turnover_files as tf
        on bt.file_name = tf.file_name

)

, month_numbers as (

    {{ alr_month_numbers() }}

)

-- Rank on a narrow key projection before joining back the ~190 wide columns
-- so the window sort does not buffer or spill the full beneficiary payload.
, ranked_months as (

    select
          eb.bene_mbi_id
        , eb.file_name
        , m.month_number
        , cast({{ dbt.dateadd('month', 'm.month_number - 1', 'dp.period_start_date') }} as date) as enroll_month
        , row_number() over (
            partition by
                  eb.bene_mbi_id
                , cast({{ dbt.dateadd('month', 'm.month_number - 1', 'dp.period_start_date') }} as date)
            order by dp.performance_year, dp.priority, dp.iteration desc nulls last
          ) as row_number
    from enriched_beneficiaries as eb
    inner join delivery_parameters as dp
        on eb.file_name = dp.file_name
    cross join month_numbers as m

)

select
      rm.row_number
    , rm.enroll_month
    , rm.month_number
    , {{ aalr1_enroll_flag_case('rm.month_number', 'eb') }} as enroll_flag
    , {{ aalr1_attribute_columns('eb') }}
    , eb.directory_name
    , dp.file_name
    , dp.file_type as FILE_TYPE
    , dp.file_period as FILE_PERIOD
    , dp.performance_year as PERFORMANCE_YEAR
    , dp.iteration as ITERATION
    , dp.delivery_id as DELIVERY_ID
    , dp.report_year
    , dp.period_start_date
    , dp.period_end_date
    , dp.priority
    , dp.alr_file_type
    , {{ aalr_enrichment_columns('eb') }}
    , lbt.plur_r05
    , lbt.ab_r01
    , lbt.hmo_r03
    , lbt.no_us_r02
    , lbt.mdm_r04
    , lbt.nofnd_r06
from ranked_months as rm
inner join enriched_beneficiaries as eb
    on rm.bene_mbi_id = eb.bene_mbi_id
   and rm.file_name = eb.file_name
inner join delivery_parameters as dp
    on rm.file_name = dp.file_name
left join ranked_beneficiary_turnover as lbt
    on eb.bene_mbi_id = lbt.bene_mbi_id
   and dp.performance_year = lbt.performance_year
   and lbt.rn = 1
