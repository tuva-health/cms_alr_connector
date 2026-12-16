/*
    The settlement population (TUVA-113): every beneficiary a settlement
    (STLMT) AALR lists, one row per beneficiary and settlement delivery.

    CMS's final settlement bundle for a performance year carries an AALR for
    that year (AALR.Y2025.D259999 for PY2025), with the beneficiaries CMS
    reconciled the year on and their scores and person-years. It never
    governs a month: enrollment, provider_attribution and aalr_history keep
    the quarterly, initial and benchmark ALRs (aalr_governing_file), and the
    settlement sits beside them here, so the settlement population can be
    scored on its own.

    Each row carries the delivery's Table 1-1 row as staged (EnrollFlag1..12,
    the CMS-HCC scores, HCC flags, demographics, bene_psnyrs_dual), its
    mssp_file_parameters period, the top TIN and NPI from its own Tables 1-2
    and 1-4 (aalr_top_tin_and_npi, as in aalr_history), and its own Table 1-6
    and 1-9 fields, including the person-years bene_psnyrs and
    bene_psnyrs_lis_dual. Every table is joined on delivery_id.

    A STLMT bundle comes embargoed (T0000000) and unembargoed (T1111111). In
    the one real bundle seen so far the settlement workbook shipped in both,
    byte-identical, but the settlement AALR only in the embargoed copy. A
    settlement AALR delivered more than once keeps every delivery here, and
    is_latest_delivery marks the rows of each ACO and performance year's
    latest T-stamp (text order), the only delivery's when there is one. A
    beneficiary listed only in an earlier copy has no is_latest_delivery row.
    A beneficiary with no Table 1-9 row in its delivery has NULL person-years.
*/

with settlement_deliveries as (

    select
          df.file_name
        , df.file_type
        , df.file_period
        , df.performance_year
        , df.iteration
        , df.alr_file_type
        , df.delivery_id
        , df.aco_id
        , df.t_stamp
        , df.t_stamp = max(df.t_stamp) over (
            partition by df.aco_id, df.performance_year
          ) as is_latest_delivery
        , afp.report_year
        , afp.period_start_date
        , afp.period_end_date
    from (
        {{ alr_distinct_files(ref('stg_aalr1_assigned_beneficiaries')) }}
    ) as df
    -- aalr_file_parameters (TUVA-164): a settlement with no row keeps its rows
    -- here, with a NULL period, and alr_file_without_file_parameters names it.
    left join {{ ref('aalr_file_parameters') }} as afp
        on df.performance_year = cast(afp.performance_year as {{ dbt.type_string() }})
       and df.file_period = afp.file_period
       and df.alr_file_type = afp.file_type
    where df.alr_file_type = 'settlement'

)

, {{ aalr_enriched_beneficiaries('settlement_deliveries') }}

select
      {{ aalr1_attribute_columns('eb', include_enrollflags=true) }}
    , eb.directory_name
    , sd.file_name
    , sd.file_type as FILE_TYPE
    , sd.file_period as FILE_PERIOD
    , sd.performance_year as PERFORMANCE_YEAR
    , sd.iteration as ITERATION
    , sd.alr_file_type as ALR_FILE_TYPE
    , sd.delivery_id as DELIVERY_ID
    , sd.aco_id
    , sd.t_stamp
    , sd.is_latest_delivery
    , sd.report_year
    , sd.period_start_date
    , sd.period_end_date
    , {{ aalr_enrichment_columns('eb') }}
from enriched_beneficiaries as eb
inner join settlement_deliveries as sd
    on eb.file_name = sd.file_name
