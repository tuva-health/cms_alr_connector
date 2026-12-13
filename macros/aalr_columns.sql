{#-
    Canonical Table 1-1 (stg_aalr1_assigned_beneficiaries) and delivery
    enrichment column lists, shared across aalr_history,
    aalr_history_filtered, aalr_settlement_population and enrollment so column
    definitions live in one place without runtime catalog lookups.
-#}

{% macro aalr1_hcc_and_score_columns(relation_alias=none) %}
{%- set p = (relation_alias ~ '.') if relation_alias else '' -%}
{%- for i in range(1, 121) -%}
    {{ p }}hcc_col_{{ i }},
{% endfor -%}
{%- for i in range(1, 13) -%}
    {{ p }}bene_rsk_r_scre_{{ '%02d' % i }},
{% endfor -%}
    {{ p }}esrd_score,
    {{ p }}dis_score,
    {{ p }}agdu_score,
    {{ p }}agnd_score,
    {{ p }}dem_esrd_score,
    {{ p }}dem_dis_score,
    {{ p }}dem_agdu_score,
    {{ p }}dem_agnd_score,
    {{ p }}new_enrollee,
    {{ p }}lti_status,
    {{ p }}bene_race_cd,
    {{ p }}bene_psnyrs_dual
{%- endmacro %}

{% macro aalr1_attribute_columns(relation_alias=none, include_enrollflags=false) %}
{%- set p = (relation_alias ~ '.') if relation_alias else '' -%}
    {{ p }}bene_mbi_id,
    {{ p }}bene_hic_num,
    {{ p }}bene_1st_name,
    {{ p }}bene_last_name,
    {{ p }}bene_sex_cd,
    {{ p }}bene_brth_dt,
    {{ p }}bene_death_dt,
    {{ p }}geo_ssa_cnty_cd_name,
    {{ p }}geo_ssa_state_name,
    {{ p }}state_county_cd,
    {{ p }}in_va_max,
    {{ p }}va_tin,
    {{ p }}va_npi,
    {{ p }}cba_flag,
    {{ p }}assignment_type,
    {{ p }}assigned_before,
    {{ p }}asg_status,
    {{ p }}partd_months,
{%- if include_enrollflags %}
{%- for i in range(1, 13) %}
    {{ p }}enrollflag{{ i }},
{%- endfor %}
{%- endif %}
    {{ p }}hcc_version,
    {{ cms_aalr_connector.aalr1_hcc_and_score_columns(relation_alias) }}
{%- endmacro %}

{% macro aalr_enrichment_columns(relation_alias=none) %}
{%- set p = (relation_alias ~ '.') if relation_alias else '' -%}
    {{ p }}top_tin as TOP_TIN,
    {{ p }}tin_em_count as TIN_EM_COUNT,
    {{ p }}top_npi as TOP_NPI,
    {{ p }}npi_em_count as NPI_EM_COUNT,
    {{ p }}va_selection_only as VA_SELECTION_ONLY,
    {{ p }}adi_natrank as ADI_NATRANK,
    {{ p }}bene_lis_status as BENE_LIS_STATUS,
    {{ p }}bene_dual_status as BENE_DUAL_STATUS,
    {{ p }}bene_psnyrs_lis_dual as BENE_PSNYRS_LIS_DUAL,
    {{ p }}bene_psnyrs as BENE_PSNYRS
{%- endmacro %}

{% macro aalr1_enroll_flag_case(month_col, relation_alias=none) %}
{%- set p = (relation_alias ~ '.') if relation_alias else '' -%}
case {{ month_col }}
{%- for i in range(1, 13) %}
    when {{ i }} then {{ p }}enrollflag{{ i }}
{%- endfor %}
end
{%- endmacro %}
