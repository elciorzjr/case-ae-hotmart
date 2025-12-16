-- 1) Top 50 produtores em faturamento - 2021

WITH purchase_2021 AS (
    SELECT 
        p.producer_id,
        pi.item_quantity,
        pi.purchase_value
    FROM purchase p
    JOIN product_item pi
        ON p.prod_item_id = pi.prod_item_id
       AND p.prod_item_partition = pi.prod_item_partition
    WHERE p.purchase_status = 'APROVADA'
      AND YEAR(p.order_date) = 2021
)

SELECT
    producer_id,
    SUM(item_quantity * purchase_value) AS total_revenue
FROM purchase_2021
GROUP BY producer_id
ORDER BY total_revenue DESC
LIMIT 50;
                              


-- 2) Top 2 produtos que mais faturaram de cada produtor

WITH purchase_items AS (
    SELECT
        p.producer_id,
        pi.product_id,
        pi.item_quantity,
        pi.purchase_value
    FROM purchase p
    JOIN product_item pi
        ON p.prod_item_id = pi.prod_item_id
       AND p.prod_item_partition = pi.prod_item_partition
    WHERE p.purchase_status = 'APROVADA'
),

revenue_per_product AS (
    SELECT
        producer_id,
        product_id,
        SUM(item_quantity * purchase_value) AS product_revenue
    FROM purchase_items
    GROUP BY producer_id, product_id
),

ranked_products AS (
    SELECT
        producer_id,
        product_id,
        product_revenue,
        ROW_NUMBER() OVER (
            PARTITION BY producer_id
            ORDER BY product_revenue DESC
        ) AS rn
    FROM revenue_per_product
)

SELECT
    producer_id,
    product_id,
    product_revenue
FROM ranked_products
WHERE rn <= 2
ORDER BY producer_id, product_revenue DESC;

