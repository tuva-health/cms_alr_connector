{#-
    Parses ALR file metadata once per distinct file_name from one or more
    staging relations.

    Reading only file_name from a staging view lets the warehouse optimizer
    prune extract_file_metadata(), date casts and score casts on the full
    table scan, so the filename parsing runs on dozens of distinct files
    instead of every beneficiary row.
-#}
{% macro alr_distinct_files(relations) %}
{%- set rel_list = relations if relations is sequence and relations is not string else [relations] -%}
select
      parsed.file_name
    , {{ dbt.split_part('parsed.file_name', "'.'", 2) }} as aco_id
    , parsed.file_type
    , parsed.file_period
    , parsed.performance_year
    , parsed.iteration
    , {{ dbt.split_part('parsed.iteration', "'_'", 1) }} as t_stamp
    , parsed.alr_file_type
    , parsed.delivery_id
from (
    select
          file_name
        , {{ cms_aalr_connector.extract_file_metadata() }}
    from (
        {%- for rel in rel_list %}
        select distinct file_name
        from {{ rel }}
        {%- if not loop.last %}
        union
        {%- endif %}
        {%- endfor %}
    ) as distinct_files
) as parsed
{% endmacro %}
