-- Create Table do dataset final (DDL)

CREATE TABLE gmv_daily (
    business_date DATE,
    subsidiary STRING,
    gmv_value DECIMAL(18,2),
    valid_from DATE,
    valid_to DATE,
    is_current BOOLEAN
)
USING DELTA
PARTITIONED BY (business_date)
LOCATION '/lake/gmv_daily';


---------------------------------------------------------------------------------------
--         * EXEMPLO DATASET FINAL POPULADO *
/*
| business_date | subsidiary    | gmv_value | valid_from | valid_to   | is_current |
| ------------- | ----------    | --------- | ---------- | ---------- | ---------- |
| 2023-01-10    | nacional      | 10000     | 2023-02-01 | 2023-02-04 | false      |
| 2023-01-10    | nacional      | 10500     | 2023-02-05 | 9999-12-31 | true       |
| 2023-01-10    | internacional | 4200      | 2023-02-05 | 9999-12-31 | true       |
*/
