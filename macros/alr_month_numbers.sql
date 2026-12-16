{#-
    Integer month offsets 1..12 matching CMS ALR EnrollFlag1..EnrollFlag12.
    Shared by aalr_governing_file and aalr_history so both expand a 12-month
    ALR window in a single scan without dbt_utils.generate_series or
    dbt_utils.unpivot's 12-branch UNION ALL.

    Cast explicitly to the warehouse's default integer type so Snowflake
    assigns NUMBER(38,0) (matching cast(... as integer)) rather than minimal
    literal precision NUMBER(2,0).
-#}
{% macro alr_month_numbers() %}
{%- for i in range(1, 13) %}
    select cast({{ i }} as {{ dbt.type_int() }}) as month_number{% if not loop.last %} union all{% endif %}
{%- endfor %}
{% endmacro %}
