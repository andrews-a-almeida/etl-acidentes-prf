# Databricks notebook source
ESPERADOS = ["datatran2024.csv", "datatran2025.csv", "datatran2026.csv"]
PASTA = "/Volumes/workspace/prf/raw/"

presentes = [f.name for f in dbutils.fs.ls(PASTA)]
faltando = [n for n in ESPERADOS if n not in presentes]
if faltando:
    raise Exception("Arquivos não encontrados no volume: " + ", ".join(faltando))
print("Os", len(ESPERADOS), "arquivos esperados existem.")

# COMMAND ----------

from pyspark.sql import functions as F

caminho = [PASTA + n for n in ESPERADOS]

df = (
    spark.read
    .option("header", True)
    .option("sep", ";")
    .option("quote", '"')
    .option("encoding", "ISO-8859-1")
    .csv(caminho)
    .withColumn("arquivo_origem", F.col("_metadata.file_name"))
    .withColumn("dt_carga", F.current_timestamp())
)

# COMMAND ----------

df.groupBy("arquivo_origem").count().orderBy("arquivo_origem").show()

# COMMAND ----------

df.select("condicao_metereologica").distinct().orderBy("condicao_metereologica").show(truncate=False)

print("tracado_via com ';':", df.filter(F.col("tracado_via").contains(";")).count())

print("uop fora do padrão:",
      df.filter(~F.col("uop").startswith("UOP") & (F.col("uop") != "N/A")).count())

# COMMAND ----------

TABELA = "workspace.prf.bronze_acidentes"
total = df.count()

if spark.catalog.tableExists(TABELA):
    anterior = spark.table(TABELA).count()
    print(f"Anterior: {anterior} | Agora: {total} | Mínimo aceito: {anterior * 0.95:.0f}")
    if total < anterior * 0.95:
        raise Exception(f"O volume caiu de {anterior} para {total} linhas (mais de 5%). Gravação cancelada.")

df.write.mode("overwrite").saveAsTable(TABELA)
print("Linhas na bronze:", spark.table(TABELA).count())

# COMMAND ----------

