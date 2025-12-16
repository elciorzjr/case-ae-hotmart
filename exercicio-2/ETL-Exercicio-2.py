from pyspark.sql import SparkSession
from pyspark.sql.functions import (
    col,
    coalesce,
    sum as spark_sum,
    lit,
    current_date,
    date_sub
)
from delta.tables import DeltaTable

spark = SparkSession.builder.appName("GMV_DAILY_SCD2_ETL").getOrCreate()

# ==============================
# 1) Data lógica de processamento (D-1)
# ==============================
processing_date = current_date()

# ==============================
# 2) Leitura das tabelas de eventos
# ==============================
purchase = spark.read.format("delta").load("/lake/purchase")
product_item = spark.read.format("delta").load("/lake/product_item")
purchase_extra = spark.read.format("delta").load("/lake/purchase_extra_info")

# ==============================
# 3) Filtrar apenas compras com pagamento efetuado
# ==============================
purchase_valid = purchase.filter(col("release_date").isNotNull())

# ==============================
# 4) Join dos eventos (dados assíncronos)
# ==============================
df = (
    purchase_valid
    .join(
        product_item,
        (purchase_valid.prod_item_id == product_item.prod_item_id) &
        (purchase_valid.prod_item_partition == product_item.prod_item_partition),
        "left"
    )
    .join(
        purchase_extra,
        (purchase_valid.purchase_id == purchase_extra.purchase_id) &
        (purchase_valid.purchase_partition == purchase_extra.purchase_partition),
        "left"
    )
)

# ==============================
# 5) Tratamento de qualidade de dados
# ==============================
df = (
    df
    .withColumn("purchase_value", coalesce(col("purchase_value"), lit(0)))
    .withColumn("subsidiary", coalesce(col("subsidiary"), lit("Não informado")))
)

# ==============================
# 6) Snapshot diário do GMV
# ==============================
gmv_snapshot = (
    df.groupBy("release_date", "subsidiary")
      .agg(spark_sum("purchase_value").alias("gmv_value"))
      .withColumnRenamed("release_date", "business_date")
      .withColumn("valid_from", processing_date)
      .withColumn("valid_to", lit("9999-12-31").cast("date"))
      .withColumn("is_current", lit(True))
)

# ==============================
# 7) Aplicação do SCD Type 2
# ==============================
delta_path = "/lake/gmv_daily"

if DeltaTable.isDeltaTable(spark, delta_path):
    delta_table = DeltaTable.forPath(spark, delta_path)

    (
        delta_table.alias("tgt")
        .merge(
            gmv_snapshot.alias("src"),
            """
            tgt.business_date = src.business_date
            AND tgt.subsidiary = src.subsidiary
            AND tgt.is_current = true
            """
        )
        # Fecha o registro atual somente se o GMV mudou
        .whenMatchedUpdate(
            condition="tgt.gmv_value <> src.gmv_value",
            set={
                "valid_to": date_sub(col("src.valid_from"), 1),
                "is_current": lit(False)
            }
        )
        # Insere novo registro quando não existir versão corrente
        .whenNotMatchedInsertAll()
        .execute()
    )

else:
    (
        gmv_snapshot
        .write
        .format("delta")
        .partitionBy("business_date")
        .save(delta_path)
    )

# ==============================
# 8) Otimização física
# ==============================
spark.sql(f"""
OPTIMIZE delta.`{delta_path}`
ZORDER BY (subsidiary)
""")