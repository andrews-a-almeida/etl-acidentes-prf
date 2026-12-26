-- =====================================================================
-- 04_prc_transformar_acidentes.sql
-- Procedure que transforma a staging nas tabelas trf_*.
-- Regras em docs/regras_transformacao.md.
-- Executar conectado como PRF no serviço FREEPDB1, com F5 (cria a procedure).
-- Para rodar a transformação depois:  EXEC prc_transformar_acidentes;
--
-- Etapas:
--   0. Trava: se a staging estiver vazia, para com erro (não apaga nada)
--   1. Esvazia as tabelas trf_* (transformação idempotente)
--   2. Grava os rejeitados (regras críticas, via vw_stg_acidentes_validacao)
--   3. Grava os acidentes tratados (conversões e regras não críticas)
--   4. Grava os avisos                      -> próxima etapa do projeto
--   5. Confirma (COMMIT) e mostra o resumo
-- =====================================================================

CREATE OR REPLACE PROCEDURE prc_transformar_acidentes AS
    v_staging     NUMBER;
    v_rejeitados  NUMBER;
    v_tratados    NUMBER;
BEGIN
    -- -----------------------------------------------------------------
    -- 0. Trava: uma staging vazia nunca segue para as tabelas tratadas
    -- -----------------------------------------------------------------
    SELECT COUNT(*) INTO v_staging FROM stg_acidentes;

    IF v_staging = 0 THEN
        RAISE_APPLICATION_ERROR(-20001,
            'Staging vazia: a carga falhou ou não rodou. Transformação cancelada.');
    END IF;

    -- -----------------------------------------------------------------
    -- 1. Esvazia as saídas (cada execução reconstrói tudo a partir da staging)
    -- -----------------------------------------------------------------
    EXECUTE IMMEDIATE 'TRUNCATE TABLE trf_avisos';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE trf_rejeitados';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE trf_acidentes';

    -- -----------------------------------------------------------------
    -- 2. Rejeitados: linhas com motivo de rejeição, com os dados originais
    --    (v.* = colunas da staging + motivo_rejeicao, na mesma ordem
    --     das colunas de trf_rejeitados; a última é dt_transformacao)
    -- -----------------------------------------------------------------
    INSERT INTO trf_rejeitados
    SELECT v.*, SYSTIMESTAMP
    FROM   vw_stg_acidentes_validacao v
    WHERE  v.motivo_rejeicao IS NOT NULL;

    v_rejeitados := SQL%ROWCOUNT;

    -- -----------------------------------------------------------------
    -- 3. Acidentes tratados: linhas sem motivo de rejeição, convertidas
    -- -----------------------------------------------------------------
    INSERT INTO trf_acidentes (
        id_acidente, data_acidente, hora_acidente, data_hora_acidente, dia_semana,
        uf, br, km, municipio, latitude, longitude,
        causa_acidente, tipo_acidente, classificacao_acidente, classificacao_derivada,
        fase_dia, sentido_via, condicao_meteorologica, tipo_pista, tracado_via, area_urbana,
        pessoas, mortos, feridos_leves, feridos_graves, ilesos, ignorados, feridos, veiculos,
        regional, delegacia, uop,
        arquivo_origem, dt_carga
    )
    SELECT
        -- Identificação e momento
        fn_inteiro(v.id),
        TO_DATE(v.data_inversa, 'YYYY-MM-DD'),
        CASE WHEN fn_texto_limpo(v.horario) IS NOT NULL
              AND VALIDATE_CONVERSION(v.horario AS DATE, 'HH24:MI:SS') = 1
             THEN TRIM(v.horario)
        END,
        CASE WHEN fn_texto_limpo(v.horario) IS NOT NULL
              AND VALIDATE_CONVERSION(v.horario AS DATE, 'HH24:MI:SS') = 1
             THEN TO_TIMESTAMP(v.data_inversa || ' ' || TRIM(v.horario), 'YYYY-MM-DD HH24:MI:SS')
        END,
        TO_CHAR(TO_DATE(v.data_inversa, 'YYYY-MM-DD'), 'fmday', 'NLS_DATE_LANGUAGE=PORTUGUESE'),

        -- Local
        CASE WHEN UPPER(fn_texto_limpo(v.uf)) IN (
                  'AC','AL','AM','AP','BA','CE','DF','ES','GO','MA','MG','MS','MT','PA',
                  'PB','PE','PI','PR','RJ','RN','RO','RR','RS','SC','SE','SP','TO')
             THEN UPPER(fn_texto_limpo(v.uf))
        END,
        fn_inteiro(v.br),
        fn_numero_br(v.km),
        UPPER(fn_texto_limpo(v.municipio)),
        CASE WHEN fn_numero_br(v.latitude)  BETWEEN -34 AND 6   THEN fn_numero_br(v.latitude)  END,
        CASE WHEN fn_numero_br(v.longitude) BETWEEN -75 AND -28 THEN fn_numero_br(v.longitude) END,

        -- Características
        fn_texto_limpo(v.causa_acidente),
        fn_texto_limpo(v.tipo_acidente),
        NVL(fn_texto_limpo(v.classificacao_acidente),
            CASE WHEN fn_inteiro(v.mortos)  > 0 THEN 'Com Vítimas Fatais'
                 WHEN fn_inteiro(v.feridos) > 0 THEN 'Com Vítimas Feridas'
                 ELSE 'Sem Vítimas'
            END),
        CASE WHEN fn_texto_limpo(v.classificacao_acidente) IS NULL THEN 'S' ELSE 'N' END,
        fn_texto_limpo(v.fase_dia),
        fn_texto_limpo(v.sentido_via),
        fn_texto_limpo(v.condicao_metereologica),
        fn_texto_limpo(v.tipo_pista),
        fn_texto_limpo(v.tracado_via),
        CASE fn_texto_limpo(v.uso_solo) WHEN 'Sim' THEN 'S' WHEN 'Não' THEN 'N' END,

        -- Contagens
        fn_inteiro(v.pessoas),
        fn_inteiro(v.mortos),
        fn_inteiro(v.feridos_leves),
        fn_inteiro(v.feridos_graves),
        fn_inteiro(v.ilesos),
        fn_inteiro(v.ignorados),
        fn_inteiro(v.feridos),
        fn_inteiro(v.veiculos),

        -- Estrutura da PRF
        fn_texto_limpo(v.regional),
        fn_texto_limpo(v.delegacia),
        fn_texto_limpo(v.uop),

        -- Controle (dt_transformacao é preenchida pelo DEFAULT)
        v.arquivo_origem,
        v.dt_carga
    FROM   vw_stg_acidentes_validacao v
    WHERE  v.motivo_rejeicao IS NULL;

    v_tratados := SQL%ROWCOUNT;

    -- -----------------------------------------------------------------
    -- 4. Avisos: próxima etapa do projeto
    -- -----------------------------------------------------------------

    -- -----------------------------------------------------------------
    -- 5. Confirma e mostra o resumo
    -- -----------------------------------------------------------------
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Linhas na staging:  ' || v_staging);
    DBMS_OUTPUT.PUT_LINE('Rejeitadas:         ' || v_rejeitados);
    DBMS_OUTPUT.PUT_LINE('Tratadas:           ' || v_tratados);

EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        RAISE;
END prc_transformar_acidentes;
/
