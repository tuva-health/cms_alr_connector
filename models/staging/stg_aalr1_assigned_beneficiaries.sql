select
      cast(bene_mbi_id as {{ dbt.type_string() }}) as bene_mbi_id
    , cast(bene_hic_num as {{ dbt.type_string() }}) as bene_hic_num
    , cast(bene_1st_name as {{ dbt.type_string() }}) as bene_1st_name
    , cast(bene_last_name as {{ dbt.type_string() }}) as bene_last_name
    , cast(bene_sex_cd as {{ dbt.type_string() }}) as bene_sex_cd
    , {{ try_to_cast_date('bene_brth_dt', 'MM/DD/YYYY') }} as bene_brth_dt
    , {{ try_to_cast_date('bene_death_dt', 'MM/DD/YYYY') }} as bene_death_dt
    , cast(geo_ssa_cnty_cd_name as {{ dbt.type_string() }}) as geo_ssa_cnty_cd_name
    , cast(geo_ssa_state_name as {{ dbt.type_string() }}) as geo_ssa_state_name
    , cast(state_county_cd as {{ dbt.type_string() }}) as state_county_cd
    , cast(in_va_max as integer) as in_va_max
    , cast(va_tin as {{ dbt.type_string() }}) as va_tin
    , cast(va_npi as {{ dbt.type_string() }}) as va_npi
    , cast(cba_flag as integer) as cba_flag
    , cast(assignment_type as integer) as assignment_type
    , cast(assigned_before as integer) as assigned_before
    , cast(asg_status as {{ dbt.type_string() }}) as asg_status
    , cast(partd_months as integer) as partd_months
    {%- for i in range(1, 13) %}
    , cast(enrollflag{{ i }} as integer) as enrollflag{{ i }}
    {%- endfor %}
    , cast(hcc_version as {{ dbt.type_string() }}) as hcc_version
    {%- for i in range(1, 121) %}
    , cast(hcc_col_{{ i }} as integer) as hcc_col_{{ i }}
    {%- endfor %}
    {%- for i in range(1, 13) %}
    , {{ cast_score('bene_rsk_r_scre_' ~ '%02d' % i) }} as bene_rsk_r_scre_{{ '%02d' % i }}
    {%- endfor %}
    , {{ cast_score('esrd_score') }} as esrd_score
    , {{ cast_score('dis_score') }} as dis_score
    , {{ cast_score('agdu_score') }} as agdu_score
    , {{ cast_score('agnd_score') }} as agnd_score
    , {{ cast_score('dem_esrd_score') }} as dem_esrd_score
    , {{ cast_score('dem_dis_score') }} as dem_dis_score
    , {{ cast_score('dem_agdu_score') }} as dem_agdu_score
    , {{ cast_score('dem_agnd_score') }} as dem_agnd_score
    , cast(new_enrollee as integer) as new_enrollee
    , cast(lti_status as integer) as lti_status
    , cast(bene_race_cd as integer) as bene_race_cd
    , {{ cast_score('bene_psnyrs_dual') }} as bene_psnyrs_dual
    , cast(directory_name as {{ dbt.type_string() }}) as directory_name
    , cast(file_name as {{ dbt.type_string() }}) as file_name
    , {{ extract_file_metadata() }}
from {{ source('cms_ssp_reports', 'aalr1_assigned_beneficiaries') }}
