# Databricks notebook source
from pyspark.sql import functions as F

NUMERO_BR = r"^-?\d{1,15}(,\d{1,10})?$"


def texto_limpo(coluna):
    """TRIM; vazio, NA e N/A viram NULL."""
    t = F.trim(F.col(coluna))
    return F.when(~(t.isNull() | t.isin("", "NA", "N/A")), t)


def numero_br(coluna):
    """Texto com vírgula decimal -> número. Formato inválido vira NULL."""
    t = texto_limpo(coluna)
    return F.when(t.rlike(NUMERO_BR),
                  F.regexp_replace(t, ",", ".").cast("decimal(25,10)"))


def inteiro(coluna):
    """Inteiro não negativo (contagens, BR, id). Senão, NULL."""
    n = numero_br(coluna)
    return F.when((n >= 0) & (n == F.floor(n)), n.cast("long"))

# COMMAND ----------

testes = spark.createDataFrame(
    [(" 146,1 ",), ("NA",), ("N/A",), ("",), (None,), ("6e+05",),
     ("-20,0240733",), ("1.234",), ("2,5",), ("-1",), ("742921",)],
    "valor string",
)

testes.select(
    "valor",
    texto_limpo("valor").alias("texto_limpo"),
    numero_br("valor").alias("numero_br"),
    inteiro("valor").alias("inteiro"),
).show(truncate=False)

# COMMAND ----------

from pyspark.sql import Window

bronze = spark.table("workspace.prf.bronze_acidentes")


def validar(df):
    """Acrescenta motivo_rejeicao (NULL = linha válida)."""
    data = F.to_date(F.try_to_timestamp(texto_limpo("data_inversa"), F.lit("yyyy-MM-dd")))
    janela_id = Window.partitionBy(inteiro("id"))
    return df.withColumn(
        "motivo_rejeicao",
        F.when(inteiro("id").isNull(), "ID_INVALIDO")
         .when(F.count(F.lit(1)).over(janela_id) > 1, "ID_DUPLICADO")
         .when(data.isNull(), "DATA_INVALIDA")
    )


validado = validar(bronze)
validado.groupBy("motivo_rejeicao").count().show()

# COMMAND ----------

amostra = bronze.filter(F.col("id") == "742921")

teste = (
    bronze
    .unionByName(amostra)
    .unionByName(amostra.withColumn("id", F.lit("9999999"))
                        .withColumn("data_inversa", F.lit("2024-02-30")))
    .unionByName(amostra.withColumn("id", F.lit("1234567")))
)

validar(teste).groupBy("motivo_rejeicao").count().orderBy("motivo_rejeicao").show()

# COMMAND ----------

UFS = ["AC","AL","AM","AP","BA","CE","DF","ES","GO","MA","MG","MS","MT","PA",
       "PB","PE","PI","PR","RJ","RN","RO","RR","RS","SC","SE","SP","TO"]
DIAS = ["domingo", "segunda-feira", "terça-feira", "quarta-feira",
        "quinta-feira", "sexta-feira", "sábado"]

data = F.to_date(F.try_to_timestamp(texto_limpo("data_inversa"), F.lit("yyyy-MM-dd")))
hora_ok = F.try_to_timestamp(texto_limpo("horario"), F.lit("HH:mm:ss")).isNotNull()
uf = F.upper(texto_limpo("uf"))
lat = numero_br("latitude")
lon = numero_br("longitude")

tratado = validado.filter(F.col("motivo_rejeicao").isNull()).select(
    # Identificação e momento
    inteiro("id").alias("id_acidente"),
    data.alias("data_acidente"),
    F.when(hora_ok, F.trim("horario")).alias("hora_acidente"),
    F.when(hora_ok, F.try_to_timestamp(F.concat_ws(" ", F.trim("data_inversa"), F.trim("horario")),
                                       F.lit("yyyy-MM-dd HH:mm:ss"))).alias("data_hora_acidente"),
    F.element_at(F.array(*[F.lit(d) for d in DIAS]), F.dayofweek(data)).alias("dia_semana"),

    # Local
    F.when(uf.isin(UFS), uf).alias("uf"),
    inteiro("br").cast("int").alias("br"),
    numero_br("km").cast("decimal(7,1)").alias("km"),
    F.upper(texto_limpo("municipio")).alias("municipio"),
    F.when(lat.between(-34, 6), lat).cast("decimal(13,10)").alias("latitude"),
    F.when(lon.between(-75, -28), lon).cast("decimal(13,10)").alias("longitude"),

    # Características
    texto_limpo("causa_acidente").alias("causa_acidente"),
    texto_limpo("tipo_acidente").alias("tipo_acidente"),
    F.coalesce(texto_limpo("classificacao_acidente"),
               F.when(inteiro("mortos") > 0, "Com Vítimas Fatais")
                .when(inteiro("feridos") > 0, "Com Vítimas Feridas")
                .otherwise("Sem Vítimas")).alias("classificacao_acidente"),
    F.when(texto_limpo("classificacao_acidente").isNull(), "S").otherwise("N").alias("classificacao_derivada"),
    texto_limpo("fase_dia").alias("fase_dia"),
    texto_limpo("sentido_via").alias("sentido_via"),
    texto_limpo("condicao_metereologica").alias("condicao_meteorologica"),
    texto_limpo("tipo_pista").alias("tipo_pista"),
    texto_limpo("tracado_via").alias("tracado_via"),
    F.when(texto_limpo("uso_solo") == "Sim", "S")
     .when(texto_limpo("uso_solo") == "Não", "N").alias("area_urbana"),

    # Contagens
    *[inteiro(c).cast("int").alias(c) for c in
      ["pessoas", "mortos", "feridos_leves", "feridos_graves",
       "ilesos", "ignorados", "feridos", "veiculos"]],

    # Estrutura da PRF
    texto_limpo("regional").alias("regional"),
    texto_limpo("delegacia").alias("delegacia"),
    texto_limpo("uop").alias("uop"),

    # Controle
    F.col("arquivo_origem"),
    F.col("dt_carga"),
    F.current_timestamp().alias("dt_transformacao"),
)

tratado.agg(
    F.count("*").alias("tratados"),
    F.sum(F.when(F.col("classificacao_derivada") == "S", 1)).alias("derivadas"),
    F.sum("mortos").alias("mortos"),
).show()

# COMMAND ----------

from functools import reduce

CONTAGENS = ["pessoas", "mortos", "feridos_leves", "feridos_graves",
             "ilesos", "ignorados", "feridos", "veiculos"]

# Valor original de cada coluna, com prefixo o_, para comparar com o tratado
originais = ["horario", "dia_semana", "uf", "br", "km", "latitude", "longitude"] + CONTAGENS
original = bronze.select(inteiro("id").alias("id_acidente"),
                         *[F.col(c).alias("o_" + c) for c in originais])
base = tratado.join(original, "id_acidente")

# Tipo 1: veio preenchido e ficou NULL  ->  (coluna na fonte, coluna tratada, código)
REGRAS_NULO = [
    ("horario",   "hora_acidente", "HORA_INVALIDA"),
    ("uf",        "uf",            "UF_INVALIDA"),
    ("br",        "br",            "BR_INVALIDO"),
    ("km",        "km",            "KM_INVALIDO"),
    ("latitude",  "latitude",      "LATITUDE_INVALIDA"),
    ("longitude", "longitude",     "LONGITUDE_INVALIDA"),
] + [(c, c, "CONTAGEM_INVALIDA") for c in CONTAGENS]


def aviso(df, coluna, valor, codigo):
    """Formato padrão de um aviso."""
    return df.select("id_acidente", F.lit(coluna).alias("coluna"),
                     valor.cast("string").alias("valor_original"),
                     F.lit(codigo).alias("codigo_aviso"), "arquivo_origem")


partes = [
    aviso(base.filter(texto_limpo("o_" + fonte).isNotNull() & F.col(tratada).isNull()),
          fonte, F.col("o_" + fonte), codigo)
    for fonte, tratada, codigo in REGRAS_NULO
]

partes.append(aviso(base.filter(texto_limpo("o_dia_semana") != F.col("dia_semana")),
                    "dia_semana", F.col("o_dia_semana"), "DIA_SEMANA_DIVERGENTE"))

soma_feridos = F.col("feridos_leves") + F.col("feridos_graves")
partes.append(aviso(base.filter(F.col("feridos") != soma_feridos), "feridos",
                    F.concat(F.lit("feridos="), F.col("feridos"), F.lit(", leves+graves="), soma_feridos),
                    "FERIDOS_INCONSISTENTE"))

soma_pessoas = F.col("mortos") + F.col("feridos") + F.col("ilesos") + F.col("ignorados")
partes.append(aviso(base.filter(F.col("pessoas") != soma_pessoas), "pessoas",
                    F.concat(F.lit("pessoas="), F.col("pessoas"), F.lit(", soma="), soma_pessoas),
                    "PESSOAS_INCONSISTENTE"))

avisos = reduce(lambda a, b: a.unionByName(b), partes)

avisos.groupBy("codigo_aviso").count().show()

# COMMAND ----------

rejeitados = (
    validado.filter(F.col("motivo_rejeicao").isNotNull())
    .withColumnRenamed("motivo_rejeicao", "motivo")
    .withColumn("dt_transformacao", F.current_timestamp())
)
avisos = avisos.withColumn("dt_transformacao", F.current_timestamp())

tratado.write.mode("overwrite").saveAsTable("workspace.prf.silver_acidentes")
rejeitados.write.mode("overwrite").saveAsTable("workspace.prf.silver_rejeitados")
avisos.write.mode("overwrite").saveAsTable("workspace.prf.silver_avisos")

n_bronze = spark.table("workspace.prf.bronze_acidentes").count()
n_tratados = spark.table("workspace.prf.silver_acidentes").count()
n_rejeitados = spark.table("workspace.prf.silver_rejeitados").count()
n_avisos = spark.table("workspace.prf.silver_avisos").count()

print(f"Bronze: {n_bronze} | Tratados: {n_tratados} | Rejeitados: {n_rejeitados} | Avisos: {n_avisos}")
print(f"Bronze: {n_bronze} | Tratados: {n_tratados} | Rejeitados: {n_rejeitados} | Avisos: {n_avisos}")
if n_bronze != n_tratados + n_rejeitados:
    raise Exception("Reconciliação falhou: bronze diferente de tratados + rejeitados.")
print("Reconciliação: OK")