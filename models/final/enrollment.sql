select
      bene_mbi_id as current_bene_mbi_id
    , cast({{ dbt.date_trunc('month', 'enroll_month') }} as date) as enrollment_start_date
    , cast({{ last_day_of_month('enroll_month') }} as date) as enrollment_end_date
    , {{ format_yyyymm('enroll_month') }} as bene_member_month
    , enroll_flag
    , bene_1st_name as bene_first_name
    , bene_last_name
    , bene_sex_cd
    , bene_brth_dt as bene_birth_date
    , bene_death_dt as bene_death_date
    , geo_ssa_cnty_cd_name
    , geo_ssa_state_name
    , state_county_cd
    , assignment_type
    , assigned_before
    , asg_status
    , partd_months
    , hcc_version
    , {{ aalr1_hcc_and_score_columns() }}
    , file_name
    , period_end_date as file_date
from {{ ref('aalr_history_filtered') }} as ahf
where ahf.enroll_flag > 0
