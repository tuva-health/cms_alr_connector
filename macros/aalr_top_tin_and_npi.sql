{#-
    CTE top_tin_and_npi (with its ranked_tin, top_tin and ranked_npi steps):
    each beneficiary's top TIN (MASTER_ID) by E&M line count in Table 1-2, and
    that TIN's top NPI by PCS count in Table 1-4, within one delivery
    (TUVA-108). Used via aalr_enriched_beneficiaries by aalr_history,
    aalr_history_filtered and aalr_settlement_population, so all three pick
    the practice and provider the same way. Emits the CTEs
    comma-separated, without a leading or trailing comma.

    Pass deliveries_cte (a CTE with distinct delivery_id) to filter Table 1-2
    before ranking, so aalr_settlement_population only ranks settlement
    deliveries and aalr_history skips settlement and unmatched deliveries.
    Table 1-4 is inner-joined to top_tin before ranking so non-winning TINs
    are discarded prior to sorting, and only the columns needed for ranking
    are selected so the staging views' date casts and extra metadata splits
    are pruned.

    The delivery is DELIVERY_ID, the file name without its _1-<table>.csv
    suffix. Not (aco_id, performance year, file period, t_stamp): a
    settlement AALR and the initial assignment can share all four (TUVA-152).
    A plain row_number() + rn = 1, not dbt_utils.deduplicate: its default
    implementation (used on DuckDB) re-joins the ranked rows with a NATURAL
    JOIN on every column, and NULL = NULL never matches, so every row with a
    blank column (BENE_HIC_NUM, BENE_DEATH_DT) dropped out (TUVA-112).
    Ties on the count go to the lowest MASTER_ID / NPI_USED (our choice: CMS
    breaks them on the most recent primary care service date, which the ALR
    does not carry). NULLS LAST is explicit because Snowflake sorts NULLs first
    on DESC and DuckDB last.
-#}
{% macro aalr_top_tin_and_npi(deliveries_cte=none) %}
ranked_tin as (
    select
          tin.bene_mbi_id
        , tin.delivery_id
        , tin.master_id
        , tin.b_em_line_cnt_t
        , row_number() over (
            partition by tin.bene_mbi_id, tin.delivery_id
            order by tin.b_em_line_cnt_t desc nulls last, tin.master_id asc nulls last
          ) as rn
    from {{ ref('stg_aalr2_assigned_beneficiaries_tin') }} as tin
    {%- if deliveries_cte is not none %}
    inner join (select distinct delivery_id from {{ deliveries_cte }}) as d
        on tin.delivery_id = d.delivery_id
    {%- endif %}
),

top_tin as (
    select
          bene_mbi_id
        , delivery_id
        , master_id
        , b_em_line_cnt_t
    from ranked_tin
    where rn = 1
),

ranked_npi as (
    select
          npi.bene_mbi_id
        , npi.delivery_id
        , npi.npi_used
        , npi.pcs_count
        , row_number() over (
            partition by npi.bene_mbi_id, npi.delivery_id
            order by npi.pcs_count desc nulls last, npi.npi_used asc nulls last
          ) as rn
    from {{ ref('stg_aalr4_assigned_beneficiaries_tin_npi') }} as npi
    inner join top_tin as tt
        on npi.bene_mbi_id = tt.bene_mbi_id
       and npi.delivery_id = tt.delivery_id
       and npi.master_id = tt.master_id
),

top_tin_and_npi as (
    select
          tt.bene_mbi_id
        , tt.delivery_id
        , tt.master_id as top_tin
        , tt.b_em_line_cnt_t as tin_em_count
        , tn.npi_used as top_npi
        , tn.pcs_count as npi_em_count
    from top_tin as tt
    left join ranked_npi as tn
        on tt.bene_mbi_id = tn.bene_mbi_id
       and tt.delivery_id = tn.delivery_id
       and tn.rn = 1
)
{% endmacro %}
