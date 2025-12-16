-- Consulta: GMV diário por subsidiária

SELECT
    business_date,
    subsidiary,
    SUM(gmv_value) AS gmv_daily
FROM gmv_daily
WHERE is_current = true
GROUP BY business_date, subsidiary
ORDER BY business_date;

-------------------------------------------------------------------------------------------
--                         * BONUS *

--  Consultar o valor de Jan/2023 em 31/03/2023 e o valor de Jan/2023 no dia de hoje

-- Valor como era em 31/03/2023

/* 
SELECT *
FROM gmv_daily
WHERE business_date BETWEEN '2023-01-01' AND '2023-01-31'
  AND DATE '2023-03-31' BETWEEN valid_from AND valid_to;  
*/

-- Valor hoje

/*
SELECT *
FROM gmv_daily
WHERE business_date BETWEEN '2023-01-01' AND '2023-01-31'
  AND is_current = true;
*/

