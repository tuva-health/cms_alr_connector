{#-
    Columns parsed from an ALR FILE_NAME
    (P.A<ACO>.ACO.<QALR|AALR>.[<period>.]D<YY>9999.T<nnnnnnn>_1-<table>.csv).

    ALR_FILE_TYPE classifies the delivery with mssp_file_parameters.file_type's
    values, plus the settlement AALR (TUVA-152):
      quarterly   QALR
      initial     AALR with no period token (HASSGN initial assignment)
      benchmark   AALR whose Y<yyyy> period is earlier than its performance
                  year (BNMRK bundle: PY2025 ships Y2022..Y2024)
      settlement  AALR whose Y<yyyy> period is its own performance year (STLMT
                  bundle: AALR.Y2025.D259999 for PY2025)
    Anything else (a later Y<yyyy>, any other period token, a NULL FILE_NAME)
    is NULL. The settlement rule assumes CMS stamps the settlement with its own
    performance year's D<YY>, as the D259999 bundle for PY2025 does; one
    stamped D<YY+1> would read as a benchmark. A settlement AALR parses to the
    same PERFORMANCE_YEAR and FILE_PERIOD as that year's initial assignment,
    and CMS can ship both under one T-stamp, so only ALR_FILE_TYPE and
    DELIVERY_ID tell them apart.

    DELIVERY_ID is FILE_NAME without its _1-<table>.csv suffix, the same for
    every table of one delivery: join one ALR table to another on it.
-#}
{% macro extract_file_metadata(file_name='FILE_NAME') %}
{%- set p4 = "split_part(" ~ file_name ~ ", '.', 4)" -%}
{%- set p5 = "split_part(" ~ file_name ~ ", '.', 5)" -%}
{%- set p6 = "split_part(" ~ file_name ~ ", '.', 6)" -%}
{%- set p7 = "split_part(" ~ file_name ~ ", '.', 7)" -%}
{%- set is_initial = p5 ~ " LIKE 'D%'" -%}
{%- set p6_year = "concat('20', substring(" ~ p6 ~ ", 2, 2))" -%}
    {{ p4 }} as FILE_TYPE,
    CASE WHEN {{ is_initial }}
        THEN concat('Y20', substring({{ p5 }}, 2, 2))
        ELSE {{ p5 }}
    END AS FILE_PERIOD,
    CASE WHEN {{ is_initial }}
        THEN concat('20', substring({{ p5 }}, 2, 2))
        ELSE {{ p6_year }}
    END as PERFORMANCE_YEAR,
    CASE WHEN {{ is_initial }}
        THEN {{ p6 }}
        ELSE {{ p7 }}
    END as ITERATION,
    CASE
        WHEN {{ p4 }} = 'QALR' THEN 'quarterly'
        WHEN {{ p4 }} <> 'AALR' THEN NULL
        WHEN {{ is_initial }} THEN 'initial'
        WHEN {{ p5 }} NOT LIKE 'Y%' THEN NULL
        WHEN substring({{ p5 }}, 2, 4) = {{ p6_year }} THEN 'settlement'
        WHEN substring({{ p5 }}, 2, 4) < {{ p6_year }} THEN 'benchmark'
    END AS ALR_FILE_TYPE,
    split_part({{ file_name }}, '_', 1) AS DELIVERY_ID
{% endmacro %}
