-- =====================================================================
-- 03_vw_stg_acidentes_validacao.sql
-- View que aplica as REGRAS CRÍTICAS a cada linha da staging e diz se
-- ela deve ser rejeitada (e por quê). Usada pela procedure de transformação.
-- Executar conectado como PRF no serviço FREEPDB1.
--
-- motivo_rejeicao = NULL  -> a linha segue para trf_acidentes
-- motivo_rejeicao = texto -> a linha vai para trf_rejeitados
--
-- A ordem do CASE define a prioridade: se uma linha tiver dois problemas,
-- vale o primeiro motivo da lista.
-- =====================================================================

CREATE OR REPLACE VIEW vw_stg_acidentes_validacao AS
SELECT
    s.*,
    CASE
        WHEN fn_inteiro(s.id) IS NULL
            THEN 'ID_INVALIDO'
        WHEN COUNT(*) OVER (PARTITION BY fn_inteiro(s.id)) > 1
            THEN 'ID_DUPLICADO'
        WHEN fn_texto_limpo(s.data_inversa) IS NULL
          OR VALIDATE_CONVERSION(s.data_inversa AS DATE, 'YYYY-MM-DD') = 0
            THEN 'DATA_INVALIDA'
    END AS motivo_rejeicao
FROM stg_acidentes s;

COMMENT ON TABLE vw_stg_acidentes_validacao IS 'Staging + motivo de rejeição pelas regras críticas (NULL = linha válida).';
