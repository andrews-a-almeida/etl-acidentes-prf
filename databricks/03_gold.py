# Databricks notebook source
from pyspark.sql import functions as F

silver = spark.table("workspace.prf.silver_acidentes")

if silver.limit(1).count() == 0:
    raise Exception("silver_acidentes vazia: a transformação falhou ou não rodou. Atualização cancelada.")

COLUNAS_HASH = [
    "id_acidente", "data_acidente", "hora_acidente", "uf", "br", "km", "municipio",
    "latitude", "longitude", "causa_acidente", "tipo_acidente", "classificacao_acidente",
    "classificacao_derivada", "fase_dia", "sentido_via", "condicao_meteorologica",
    "tipo_pista", "tracado_via", "area_urbana", "pessoas", "mortos", "feridos_leves",
    "feridos_graves", "ilesos", "ignorados", "feridos", "veiculos",
    "regional", "delegacia", "uop",
]

hash_linha = F.md5(F.concat_ws("|", *[F.coalesce(F.col(c).cast("string"), F.lit("")) for c in COLUNAS_HASH]))

novo = silver.withColumn("hash_linha", hash_linha)

novo.select("id_acidente", "mortos", "hash_linha").show(3, truncate=False)

# COMMAND ----------

GOLD = "workspace.prf.gold_acidentes"
HISTORICO = "workspace.prf.gold_acidentes_historico"

if not spark.catalog.tableExists(GOLD):
    (novo.withColumn("situacao", F.lit("ATIVO"))
         .withColumn("dt_inclusao", F.current_timestamp())
         .withColumn("dt_alteracao", F.lit(None).cast("timestamp"))
         .limit(0)
         .write.saveAsTable(GOLD))
    spark.sql(f"ALTER TABLE {GOLD} ADD CONSTRAINT ck_situacao CHECK (situacao IN ('ATIVO', 'REMOVIDO'))")
    print("Tabela", GOLD, "criada.")

if not spark.catalog.tableExists(HISTORICO):
    (spark.table(GOLD)
         .withColumn("tipo_mudanca", F.lit("ALTERADO"))
         .withColumn("dt_registro", F.current_timestamp())
         .limit(0)
         .write.saveAsTable(HISTORICO))
    spark.sql(f"ALTER TABLE {HISTORICO} ADD CONSTRAINT ck_tipo CHECK (tipo_mudanca IN ('ALTERADO', 'REMOVIDO'))")
    print("Tabela", HISTORICO, "criada.")

print("Gold:", spark.table(GOLD).count(), "| Histórico:", spark.table(HISTORICO).count())

# COMMAND ----------

gold = spark.table(GOLD)
ativos = gold.filter(F.col("situacao") == "ATIVO")

n_novos = novo.join(gold, "id_acidente", "left_anti").count()

alterados = (
    gold.alias("g")
    .join(novo.alias("n"), F.col("g.id_acidente") == F.col("n.id_acidente"))
    .filter(F.col("g.hash_linha") != F.col("n.hash_linha"))
    .select("g.*")
)
removidos = ativos.join(novo, "id_acidente", "left_anti")

n_alterados = alterados.count()
n_removidos = removidos.count()
n_ativos = ativos.count()

print(f"Novos: {n_novos} | Alterados: {n_alterados} | Removidos: {n_removidos} | Ativos antes: {n_ativos}")

if n_ativos > 0 and n_removidos > n_ativos * 0.05:
    raise Exception(f"{n_removidos} de {n_ativos} acidentes sumiriam (mais de 5%). "
                    "Verifique a carga. Atualização cancelada.")

# COMMAND ----------

agora = F.current_timestamp()

(
    alterados.withColumn("tipo_mudanca", F.lit("ALTERADO")).withColumn("dt_registro", agora)
    .unionByName(removidos.withColumn("tipo_mudanca", F.lit("REMOVIDO")).withColumn("dt_registro", agora))
    .write.mode("append").saveAsTable(HISTORICO)
)

novo.createOrReplaceTempView("novo")

COLUNAS = novo.columns
set_dados = ",\n        ".join(f"g.{c} = n.{c}" for c in COLUNAS if c != "id_acidente")
lista_colunas = ", ".join(COLUNAS)
lista_valores = ", ".join(f"n.{c}" for c in COLUNAS)

resultado = spark.sql(f"""
    MERGE INTO {GOLD} g
    USING novo n
    ON g.id_acidente = n.id_acidente

    WHEN MATCHED AND (g.hash_linha <> n.hash_linha OR g.situacao = 'REMOVIDO') THEN UPDATE SET
        {set_dados},
        g.situacao = 'ATIVO',
        g.dt_alteracao = current_timestamp()

    WHEN NOT MATCHED THEN INSERT ({lista_colunas}, situacao, dt_inclusao)
        VALUES ({lista_valores}, 'ATIVO', current_timestamp())

    WHEN NOT MATCHED BY SOURCE AND g.situacao = 'ATIVO' THEN UPDATE SET
        g.situacao = 'REMOVIDO',
        g.dt_alteracao = current_timestamp()
""")

resultado.show()
print(f"Resumo: novos={n_novos}, alterados={n_alterados}, removidos={n_removidos}")

# COMMAND ----------

n_silver = spark.table("workspace.prf.silver_acidentes").count()
n_ativos = spark.table(GOLD).filter(F.col("situacao") == "ATIVO").count()

print(f"Silver: {n_silver} | Ativos na Gold: {n_ativos}")
if n_silver != n_ativos:
    raise Exception("Reconciliação falhou: ativos na Gold diferente da Silver.")
print("Reconciliação: OK")