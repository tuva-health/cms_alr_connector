{#-
    CTEs enriching Table 1-1 beneficiaries with their delivery's top TIN/NPI
    (Tables 1-2 & 1-4 via aalr_top_tin_and_npi), Table 1-6 (voluntary
    alignment) and Table 1-9 (underserved / person-years), scoped to a
    caller-provided deliveries_cte (must contain distinct file_name and
    delivery_id).

    Shared by aalr_history, aalr_history_filtered and
    aalr_settlement_population so all three join the five ALR tables at the
    1x beneficiary-delivery grain (before any 12-month expansion) using the
    exact same delivery_id rules (TUVA-108, TUVA-152). Emits CTEs ending in
    enriched_beneficiaries, comma-separated, without a leading or trailing
    comma.
-#}
{% macro aalr_enriched_beneficiaries(deliveries_cte) %}
{{ cms_aalr_connector.aalr_top_tin_and_npi(deliveries_cte=deliveries_cte) }},

enriched_deliveries as (
    select distinct delivery_id
    from {{ deliveries_cte }}
),

filtered_aalr6 as (
    select
          baov.bene_mbi_id
        , baov.delivery_id
        , baov.va_selection_only
    from {{ ref('stg_aalr6_beneficiaries_assignable_or_voluntary') }} as baov
    inner join enriched_deliveries as d
        on baov.delivery_id = d.delivery_id
),

filtered_aalr9 as (
    select
          bu.bene_mbi_id
        , bu.delivery_id
        , bu.adi_natrank
        , bu.bene_lis_status
        , bu.bene_dual_status
        , bu.bene_psnyrs_lis_dual
        , bu.bene_psnyrs
    from {{ ref('stg_aalr9_beneficiaries_underserved') }} as bu
    inner join enriched_deliveries as d
        on bu.delivery_id = d.delivery_id
),

enriched_beneficiaries as (
    select
          {{ cms_aalr_connector.aalr1_attribute_columns('aalr1', include_enrollflags=true) }}
        , aalr1.directory_name
        , aalr1.file_name
        , d.delivery_id
        , ttn.top_tin
        , ttn.tin_em_count
        , ttn.top_npi
        , ttn.npi_em_count
        , baov.va_selection_only
        , bu.adi_natrank
        , bu.bene_lis_status
        , bu.bene_dual_status
        , bu.bene_psnyrs_lis_dual
        , bu.bene_psnyrs
    from {{ ref('stg_aalr1_assigned_beneficiaries') }} as aalr1
    inner join {{ deliveries_cte }} as d
        on aalr1.file_name = d.file_name
    left join top_tin_and_npi as ttn
        on aalr1.bene_mbi_id = ttn.bene_mbi_id
       and d.delivery_id = ttn.delivery_id
    left join filtered_aalr6 as baov
        on aalr1.bene_mbi_id = baov.bene_mbi_id
       and d.delivery_id = baov.delivery_id
    left join filtered_aalr9 as bu
        on aalr1.bene_mbi_id = bu.bene_mbi_id
       and d.delivery_id = bu.delivery_id
)
{% endmacro %}
