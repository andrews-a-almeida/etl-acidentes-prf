-- =====================================================================
-- 02_controle_execucoes.sql
-- Registro de cada execução do pipeline (uma linha por etapa executada).
-- Executar conectado como PRF, com F5.
--
--   ctl_execucoes   -> tabela do registro
--   prc_log_inicio  -> chamada no começo de uma etapa (status EM_ANDAMENTO)
--   prc_log_fim     -> chamada no fim (SUCESSO ou ERRO, horário e números)
--
-- As duas procedures usam PRAGMA AUTONOMOUS_TRANSACTION: gravam o log
-- numa transação própria. Assim, se a etapa der erro e fizer ROLLBACK,
-- o registro do erro NÃO é desfeito junto.
-- =====================================================================


CREATE TABLE ctl_execucoes (
    id_execucao     NUMBER GENERATED ALWAYS AS IDENTITY,
    etapa           VARCHAR2(30 CHAR)    NOT NULL,
    status          VARCHAR2(15 CHAR)    DEFAULT 'EM_ANDAMENTO' NOT NULL,
    dt_inicio       TIMESTAMP            DEFAULT SYSTIMESTAMP NOT NULL,
    dt_fim          TIMESTAMP,
    qtd_entrada     NUMBER,
    qtd_ok          NUMBER,
    qtd_rejeitadas  NUMBER,
    resumo          VARCHAR2(1000 CHAR),
    mensagem_erro   VARCHAR2(4000 CHAR),

    CONSTRAINT pk_ctl_execucoes PRIMARY KEY (id_execucao),
    CONSTRAINT ck_ctl_status    CHECK (status IN ('EM_ANDAMENTO', 'SUCESSO', 'ERRO'))
);

COMMENT ON TABLE ctl_execucoes IS 'Registro de cada execução das etapas do pipeline.';


-- ---------------------------------------------------------------------
-- prc_log_inicio: cria o registro e devolve o id dele
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE prc_log_inicio (
    p_etapa        IN  VARCHAR2,
    p_id_execucao  OUT NUMBER
) AS
    PRAGMA AUTONOMOUS_TRANSACTION;
BEGIN
    INSERT INTO ctl_execucoes (etapa)
    VALUES (p_etapa)
    RETURNING id_execucao INTO p_id_execucao;

    COMMIT;
END prc_log_inicio;
/


-- ---------------------------------------------------------------------
-- prc_log_fim: fecha o registro com o status e os números
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE prc_log_fim (
    p_id_execucao     IN NUMBER,
    p_status          IN VARCHAR2,
    p_qtd_entrada     IN NUMBER   DEFAULT NULL,
    p_qtd_ok          IN NUMBER   DEFAULT NULL,
    p_qtd_rejeitadas  IN NUMBER   DEFAULT NULL,
    p_resumo          IN VARCHAR2 DEFAULT NULL,
    p_mensagem_erro   IN VARCHAR2 DEFAULT NULL
) AS
    PRAGMA AUTONOMOUS_TRANSACTION;
BEGIN
    UPDATE ctl_execucoes
    SET    status         = p_status,
           dt_fim         = SYSTIMESTAMP,
           qtd_entrada    = p_qtd_entrada,
           qtd_ok         = p_qtd_ok,
           qtd_rejeitadas = p_qtd_rejeitadas,
           resumo         = p_resumo,
           mensagem_erro  = SUBSTR(p_mensagem_erro, 1, 4000)
    WHERE  id_execucao = p_id_execucao;

    COMMIT;
END prc_log_fim;
/
