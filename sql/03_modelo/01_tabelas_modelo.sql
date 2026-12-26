-- =====================================================================
-- 01_tabelas_modelo.sql
-- Tabelas permanentes (não são apagadas a cada execução).
-- Executar conectado como PRF, com F5.
--
--   acidentes            -> versão mais atual de cada acidente
--   acidentes_historico  -> versões antigas (de acidentes alterados ou removidos)
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1) acidentes
-- Mesmas colunas da trf_acidentes + colunas de controle.
-- ---------------------------------------------------------------------
CREATE TABLE acidentes AS
SELECT *
FROM   trf_acidentes
WHERE  1 = 0;

ALTER TABLE acidentes ADD (
    hash_linha    VARCHAR2(32 CHAR),
    situacao      VARCHAR2(10 CHAR) DEFAULT 'ATIVO' NOT NULL,
    dt_inclusao   TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
    dt_alteracao  TIMESTAMP,
    CONSTRAINT pk_acidentes PRIMARY KEY (id_acidente),
    CONSTRAINT ck_acidentes_situacao CHECK (situacao IN ('ATIVO', 'REMOVIDO'))
);

COMMENT ON TABLE  acidentes              IS 'Versão mais atual de cada acidente. Tabela final, usada nas análises.';
COMMENT ON COLUMN acidentes.hash_linha   IS 'Impressão digital dos dados do acidente. Se mudar, o acidente foi alterado na fonte.';
COMMENT ON COLUMN acidentes.situacao     IS 'ATIVO = está no arquivo mais recente; REMOVIDO = sumiu do arquivo.';
COMMENT ON COLUMN acidentes.dt_inclusao  IS 'Quando o acidente entrou pela primeira vez.';
COMMENT ON COLUMN acidentes.dt_alteracao IS 'Quando o acidente foi alterado ou removido pela última vez.';


-- ---------------------------------------------------------------------
-- 2) acidentes_historico
-- Mesmas colunas da acidentes + o tipo de mudança e quando foi registrada.
-- ---------------------------------------------------------------------
CREATE TABLE acidentes_historico AS
SELECT *
FROM   acidentes
WHERE  1 = 0;

ALTER TABLE acidentes_historico ADD (
    tipo_mudanca  VARCHAR2(10 CHAR) NOT NULL,
    dt_registro   TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT ck_historico_tipo CHECK (tipo_mudanca IN ('ALTERADO', 'REMOVIDO'))
);

COMMENT ON TABLE  acidentes_historico              IS 'Versões antigas dos acidentes que foram alterados ou removidos na fonte.';
COMMENT ON COLUMN acidentes_historico.tipo_mudanca IS 'ALTERADO = os dados mudaram; REMOVIDO = o acidente sumiu do arquivo.';
COMMENT ON COLUMN acidentes_historico.dt_registro  IS 'Quando a versão antiga foi guardada aqui.';
