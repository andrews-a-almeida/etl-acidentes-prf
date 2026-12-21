-- =====================================================================
-- carga_stg_acidentes_2024.ctl
-- Arquivo de controle do SQL*Loader: descreve como ler o CSV da PRF
-- e em qual tabela/colunas gravar cada campo.
--
-- Como rodar (no terminal, a partir da pasta raiz do projeto):
--   sqlldr userid=prf@//localhost:1521/FREEPDB1 control=sql\01_staging\carga_stg_acidentes_2024.ctl log=logs\carga_stg_2024.log
-- A senha é pedida no terminal (nunca escrever a senha neste arquivo).
-- =====================================================================

OPTIONS (SKIP=1, ERRORS=50)
LOAD DATA
CHARACTERSET WE8ISO8859P1
INFILE   'data\raw\datatran2024.csv'
BADFILE  'data\rejected\datatran2024.bad'
APPEND
INTO TABLE stg_acidentes
FIELDS TERMINATED BY ';' OPTIONALLY ENCLOSED BY '"'
TRAILING NULLCOLS
(
    id,
    data_inversa,
    dia_semana,
    horario,
    uf,
    br,
    km,
    municipio,
    causa_acidente,
    tipo_acidente,
    classificacao_acidente,
    fase_dia,
    sentido_via,
    condicao_metereologica,
    tipo_pista,
    tracado_via,
    uso_solo,
    pessoas,
    mortos,
    feridos_leves,
    feridos_graves,
    ilesos,
    ignorados,
    feridos,
    veiculos,
    latitude,
    longitude,
    regional,
    delegacia,
    uop,
    arquivo_origem  CONSTANT 'datatran2024.csv'
)
