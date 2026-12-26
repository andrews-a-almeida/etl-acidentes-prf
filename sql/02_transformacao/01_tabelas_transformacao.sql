-- =====================================================================
-- 01_tabelas_transformacao.sql
-- Tabelas de saída da TRANSFORMAÇÃO (regras em docs/regras_transformacao.md).
-- Executar conectado como PRF no serviço FREEPDB1.
--
--   trf_acidentes   -> acidentes válidos, com os tipos corretos
--   trf_rejeitados  -> linhas que falharam numa regra crítica (+ motivo)
--   trf_avisos      -> problemas não críticos de linhas que seguiram
--
-- Diferente da staging, aqui existem RESTRIÇÕES (constraints): a tabela
-- tratada só aceita dados que obedecem às regras.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1) Acidentes tratados
-- ---------------------------------------------------------------------
CREATE TABLE trf_acidentes (
    -- Identificação e momento
    id_acidente             NUMBER(10)          NOT NULL,
    data_acidente           DATE                NOT NULL,
    hora_acidente           VARCHAR2(8 CHAR),
    data_hora_acidente      TIMESTAMP(0),
    dia_semana              VARCHAR2(20 CHAR),

    -- Local
    uf                      CHAR(2 CHAR),
    br                      NUMBER(3),
    km                      NUMBER(7,1),
    municipio               VARCHAR2(100 CHAR),
    latitude                NUMBER(13,10),
    longitude               NUMBER(13,10),

    -- Características
    causa_acidente          VARCHAR2(200 CHAR),
    tipo_acidente           VARCHAR2(100 CHAR),
    classificacao_acidente  VARCHAR2(50 CHAR),
    classificacao_derivada  CHAR(1 CHAR)        NOT NULL,
    fase_dia                VARCHAR2(30 CHAR),
    sentido_via             VARCHAR2(30 CHAR),
    condicao_meteorologica  VARCHAR2(50 CHAR),
    tipo_pista              VARCHAR2(30 CHAR),
    tracado_via             VARCHAR2(200 CHAR),
    area_urbana             CHAR(1 CHAR),

    -- Contagens
    pessoas                 NUMBER(4),
    mortos                  NUMBER(4),
    feridos_leves           NUMBER(4),
    feridos_graves          NUMBER(4),
    ilesos                  NUMBER(4),
    ignorados               NUMBER(4),
    feridos                 NUMBER(4),
    veiculos                NUMBER(4),

    -- Estrutura da PRF
    regional                VARCHAR2(20 CHAR),
    delegacia               VARCHAR2(20 CHAR),
    uop                     VARCHAR2(30 CHAR),

    -- Controle
    arquivo_origem          VARCHAR2(100 CHAR)  NOT NULL,
    dt_carga                TIMESTAMP,
    dt_transformacao        TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,

    -- Restrições
    CONSTRAINT pk_trf_acidentes          PRIMARY KEY (id_acidente),
    CONSTRAINT ck_trf_area_urbana        CHECK (area_urbana IN ('S', 'N')),
    CONSTRAINT ck_trf_classif_derivada   CHECK (classificacao_derivada IN ('S', 'N')),
    CONSTRAINT ck_trf_mortos             CHECK (mortos >= 0)
);

COMMENT ON TABLE  trf_acidentes                        IS 'Acidentes da PRF tratados: tipos corretos, nulos padronizados, um registro por acidente.';
COMMENT ON COLUMN trf_acidentes.classificacao_derivada IS 'S = classificação deduzida das contagens de vítimas; N = veio da fonte.';
COMMENT ON COLUMN trf_acidentes.area_urbana            IS 'S = área urbana, N = rural (coluna uso_solo na fonte).';
COMMENT ON COLUMN trf_acidentes.dia_semana             IS 'Recalculado a partir de data_acidente (fonte de verdade).';


-- ---------------------------------------------------------------------
-- 2) Rejeitados
-- Mesmas colunas da staging (dados originais, como texto) + motivo.
-- A staging é esvaziada a cada carga, então a linha original precisa
-- ser guardada aqui para poder ser investigada depois.
-- ---------------------------------------------------------------------
CREATE TABLE trf_rejeitados AS
SELECT *
FROM   stg_acidentes
WHERE  1 = 0;

ALTER TABLE trf_rejeitados ADD (
    motivo                  VARCHAR2(30 CHAR)   NOT NULL,
    dt_transformacao        TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);

COMMENT ON TABLE  trf_rejeitados        IS 'Linhas da staging que falharam numa regra crítica, com os dados originais.';
COMMENT ON COLUMN trf_rejeitados.motivo IS 'Código da regra que rejeitou a linha (ex.: ID_INVALIDO, DATA_INVALIDA, ID_DUPLICADO).';


-- ---------------------------------------------------------------------
-- 3) Avisos
-- Um registro por problema não crítico (a linha seguiu para trf_acidentes).
-- ---------------------------------------------------------------------
CREATE TABLE trf_avisos (
    id_aviso                NUMBER GENERATED ALWAYS AS IDENTITY,
    id_acidente             NUMBER(10)          NOT NULL,
    coluna                  VARCHAR2(50 CHAR)   NOT NULL,
    valor_original          VARCHAR2(200 CHAR),
    codigo_aviso            VARCHAR2(40 CHAR)   NOT NULL,
    arquivo_origem          VARCHAR2(100 CHAR),
    dt_transformacao        TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,

    CONSTRAINT pk_trf_avisos PRIMARY KEY (id_aviso)
);

COMMENT ON TABLE  trf_avisos              IS 'Problemas não críticos encontrados na transformação (a linha seguiu, a coluna ficou NULL ou foi sinalizada).';
COMMENT ON COLUMN trf_avisos.codigo_aviso IS 'Código do aviso (ex.: KM_INVALIDO, PESSOAS_INCONSISTENTE).';
