{{ config(tags=['fixture']) }}

-- Depend on both final models so this test runs after them: a failing
-- fixture test then never skips enrollment or provider_attribution.
-- depends_on: {{ ref('enrollment') }}
-- depends_on: {{ ref('provider_attribution') }}

/*
    Fixture scenario A19: the PY2027 initial assignment in the layout CMS
    introduced with it. The HASSGN bundle holds the table CSVs in a folder,
    Y2027_ALR/HALR.A0000.Y2027_1-1.csv, and the CSV name has no P., ACO, D or
    T token. extract_file_metadata reads it as the PY2027 initial assignment
    (FILE_PERIOD Y2027, performance year 2027, alr_file_type initial), which
    mssp_file_parameters maps to the window 2025-10..2026-09.

    9TT0FK2XX16 is listed only there, flagged for all twelve months. It is
    enrolled exactly 2026-04..09: PY2026's 2026Q1 governs 2025-10..2026-03
    (the earlier performance year wins) and does not list it.
*/

{{ fixture_enrollment_months_diff('A19', '9TT0FK2XX16', [('2026-04-01', '2026-09-01')]) }}

union all

select
      'A19' as scenario
    , bene_mbi_id
    , cast(null as date) as enroll_month
    , 'file metadata ' || coalesce(file_period, 'null')
        || '/' || coalesce(cast(performance_year as {{ dbt.type_string() }}), 'null')
        || '/' || coalesce(alr_file_type, 'null')
        || '/' || coalesce(delivery_id, 'null') as failure
from {{ ref('stg_aalr1_assigned_beneficiaries') }}
where file_name = 'HALR.A0000.Y2027_1-1.csv'
  and (
        coalesce(file_period, '') <> 'Y2027'
     or coalesce(cast(performance_year as {{ dbt.type_string() }}), '') <> '2027'
     or coalesce(alr_file_type, '') <> 'initial'
     or coalesce(delivery_id, '') <> 'HALR.A0000.Y2027'
     or coalesce(file_type, '') <> 'HALR'
     or iteration is not null
  )

union all

-- The name has no T-stamp, so the governing file's is null.
select
      'A19' as scenario
    , cast(null as {{ dbt.type_string() }}) as bene_mbi_id
    , enroll_month
    , 't_stamp not null on the HALR governing file' as failure
from {{ ref('aalr_governing_file') }}
where file_name = 'HALR.A0000.Y2027_1-1.csv'
  and t_stamp is not null

union all

-- The delivery's Table 1-2 and 1-4 rows reach the months it governs.
select
      'A19' as scenario
    , bene_mbi_id
    , enroll_month
    , 'attribution not from the HALR delivery' as failure
from {{ ref('aalr_history_filtered') }}
where bene_mbi_id = '9TT0FK2XX16'
  and (top_tin is null or top_npi is null or file_name <> 'HALR.A0000.Y2027_1-1.csv')
