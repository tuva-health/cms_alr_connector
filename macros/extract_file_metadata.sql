{#-
    Columns parsed from an ALR FILE_NAME. CMS has shipped two name shapes:

      P.A<ACO>.ACO.<QALR|AALR>.[<period>.]D<YY>9999.T<nnnnnnn>_1-<table>.csv
      HALR.A<ACO>.Y<yyyy>_1-<table>.csv

    The second is the PY2027 initial assignment. Its HASSGN bundle holds the
    table CSVs in a plain folder (Y2027_ALR/), where earlier years had a
    nested zip, and the CSV name has no P., ACO, D or T token.

    ALR_FILE_TYPE classifies the delivery with mssp_file_parameters.file_type's
    values, plus the settlement AALR (TUVA-152):
      quarterly   QALR
      initial     AALR with no period token (HASSGN initial assignment), or
                  HALR with a Y<yyyy> period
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

    A HALR name carries one year and nothing else, so its Y<yyyy> is read as
    both the period and the performance year, and the file as that year's
    initial assignment. That is the only HALR delivery seen so far (one PY2027
    HASSGN bundle). If CMS ships a benchmark-year or settlement ALR under the
    same name shape, this rule would read it as an initial assignment: revisit
    it when one is seen. A HALR name has no T-stamp, so ITERATION is NULL (the models
    order it NULLS LAST, so a stamped delivery wins a tie on every warehouse), and
    a redelivery would have the same FILE_NAME and DELIVERY_ID as the
    delivery it replaces.

    DELIVERY_ID is FILE_NAME without its _1-<table>.csv suffix, the same for
    every table of one delivery: join one ALR table to another on it.
-#}
{% macro extract_file_metadata(file_name='FILE_NAME') %}
{%- set p1 = "split_part(" ~ file_name ~ ", '.', 1)" -%}
{%- set p3 = "split_part(" ~ file_name ~ ", '.', 3)" -%}
{%- set p4 = "split_part(" ~ file_name ~ ", '.', 4)" -%}
{%- set p5 = "split_part(" ~ file_name ~ ", '.', 5)" -%}
{%- set p6 = "split_part(" ~ file_name ~ ", '.', 6)" -%}
{%- set p7 = "split_part(" ~ file_name ~ ", '.', 7)" -%}
{%- set is_halr = p1 ~ " = 'HALR'" -%}
{%- set halr_period = "split_part(" ~ p3 ~ ", '_', 1)" -%}
{%- set is_initial = p5 ~ " LIKE 'D%'" -%}
{%- set p6_year = "concat('20', substring(" ~ p6 ~ ", 2, 2))" -%}
    CASE WHEN {{ is_halr }} THEN {{ p1 }} ELSE {{ p4 }} END as FILE_TYPE,
    CASE WHEN {{ is_halr }}
        THEN {{ halr_period }}
        WHEN {{ is_initial }}
        THEN concat('Y20', substring({{ p5 }}, 2, 2))
        ELSE {{ p5 }}
    END AS FILE_PERIOD,
    CASE WHEN {{ is_halr }}
        THEN CASE WHEN {{ halr_period }} LIKE 'Y%' THEN substring({{ halr_period }}, 2, 4) END
        WHEN {{ is_initial }}
        THEN concat('20', substring({{ p5 }}, 2, 2))
        ELSE {{ p6_year }}
    END as PERFORMANCE_YEAR,
    CASE WHEN {{ is_halr }}
        THEN cast(null as {{ dbt.type_string() }})
        WHEN {{ is_initial }}
        THEN {{ p6 }}
        ELSE {{ p7 }}
    END as ITERATION,
    CASE
        WHEN {{ is_halr }} THEN CASE WHEN {{ halr_period }} LIKE 'Y%' THEN 'initial' END
        WHEN {{ p4 }} = 'QALR' THEN 'quarterly'
        WHEN {{ p4 }} <> 'AALR' THEN NULL
        WHEN {{ is_initial }} THEN 'initial'
        WHEN {{ p5 }} NOT LIKE 'Y%' THEN NULL
        WHEN substring({{ p5 }}, 2, 4) = {{ p6_year }} THEN 'settlement'
        WHEN substring({{ p5 }}, 2, 4) < {{ p6_year }} THEN 'benchmark'
    END AS ALR_FILE_TYPE,
    split_part({{ file_name }}, '_', 1) AS DELIVERY_ID
{% endmacro %}
