-- =====================================================================
-- 03_prc_atualizar_acidentes.sql
-- Atualiza a tabela permanente "acidentes" a partir da trf_acidentes,
-- guardando no histórico o que mudou ou sumiu.
-- Executar conectado como PRF, com F5 (cria a procedure).
-- Para rodar depois:  EXEC prc_atualizar_acidentes;
--
-- Etapas:
--   0. Trava: trf_acidentes vazia -> para com erro
--   1. Conta os novos (para o resumo)
--   2. Alterados: guarda a versão antiga no histórico
--   3. Removidos: trava de 5%, guarda no histórico e marca REMOVIDO
--   4. MERGE: insere os novos e atualiza os alterados
--   5. Confirma, registra em ctl_execucoes e mostra o resumo
-- Depende de sql/00_setup/02_controle_execucoes.sql (prc_log_inicio/fim).
-- =====================================================================

CREATE OR REPLACE PROCEDURE prc_atualizar_acidentes AS
    v_tratados   NUMBER;
    v_ativos     NUMBER;
    v_novos      NUMBER;
    v_alterados  NUMBER;
    v_removidos  NUMBER;
    v_id_execucao NUMBER;
    v_erro        VARCHAR2(4000);
BEGIN
    -- Registra o início da etapa (status EM_ANDAMENTO)
    prc_log_inicio('ATUALIZACAO', v_id_execucao);

    -- -----------------------------------------------------------------
    -- 0. Trava: sem dados tratados, não há o que atualizar
    -- -----------------------------------------------------------------
    SELECT COUNT(*) INTO v_tratados FROM trf_acidentes;

    IF v_tratados = 0 THEN
        RAISE_APPLICATION_ERROR(-20002,
            'trf_acidentes vazia: a transformação falhou ou não rodou. Atualização cancelada.');
    END IF;

    -- -----------------------------------------------------------------
    -- 1. Novos: estão na trf_acidentes, mas ainda não na acidentes
    -- -----------------------------------------------------------------
    SELECT COUNT(*) INTO v_novos
    FROM   trf_acidentes t
    WHERE  NOT EXISTS (SELECT 1 FROM acidentes a WHERE a.id_acidente = t.id_acidente);

    -- -----------------------------------------------------------------
    -- 2. Alterados: o hash mudou. Guarda a versão ANTIGA no histórico
    --    (antes do MERGE, que vai sobrescrever com a versão nova)
    -- -----------------------------------------------------------------
    INSERT INTO acidentes_historico
    SELECT a.*, 'ALTERADO', SYSTIMESTAMP
    FROM   acidentes a
    JOIN   vw_trf_acidentes_hash t ON t.id_acidente = a.id_acidente
    WHERE  a.hash_linha <> t.hash_linha;

    v_alterados := SQL%ROWCOUNT;

    -- -----------------------------------------------------------------
    -- 3. Removidos: estavam ATIVOS, mas sumiram da trf_acidentes
    -- -----------------------------------------------------------------
    SELECT COUNT(*) INTO v_removidos
    FROM   acidentes a
    WHERE  a.situacao = 'ATIVO'
      AND  NOT EXISTS (SELECT 1 FROM trf_acidentes t WHERE t.id_acidente = a.id_acidente);

    -- Trava de segurança: se mais de 5% dos ativos "sumirem" de uma vez,
    -- o mais provável é um problema na carga (ex.: um arquivo não carregou),
    -- e não que a PRF apagou milhares de acidentes.
    SELECT COUNT(*) INTO v_ativos FROM acidentes WHERE situacao = 'ATIVO';

    IF v_ativos > 0 AND v_removidos > v_ativos * 0.05 THEN
        RAISE_APPLICATION_ERROR(-20003,
            v_removidos || ' de ' || v_ativos || ' acidentes sumiriam (mais de 5%). '
            || 'Verifique a carga. Atualização cancelada.');
    END IF;

    INSERT INTO acidentes_historico
    SELECT a.*, 'REMOVIDO', SYSTIMESTAMP
    FROM   acidentes a
    WHERE  a.situacao = 'ATIVO'
      AND  NOT EXISTS (SELECT 1 FROM trf_acidentes t WHERE t.id_acidente = a.id_acidente);

    UPDATE acidentes a
    SET    a.situacao     = 'REMOVIDO',
           a.dt_alteracao = SYSTIMESTAMP
    WHERE  a.situacao = 'ATIVO'
      AND  NOT EXISTS (SELECT 1 FROM trf_acidentes t WHERE t.id_acidente = a.id_acidente);

    -- -----------------------------------------------------------------
    -- 4. MERGE: compara a versão nova (t) com a guardada (a)
    --    - achou o id e o hash mudou (ou estava REMOVIDO)? -> UPDATE
    --    - não achou o id?                                  -> INSERT
    -- -----------------------------------------------------------------
    MERGE INTO acidentes a
    USING vw_trf_acidentes_hash t
    ON (a.id_acidente = t.id_acidente)

    WHEN MATCHED THEN UPDATE SET
        a.data_acidente          = t.data_acidente,
        a.hora_acidente          = t.hora_acidente,
        a.data_hora_acidente     = t.data_hora_acidente,
        a.dia_semana             = t.dia_semana,
        a.uf                     = t.uf,
        a.br                     = t.br,
        a.km                     = t.km,
        a.municipio              = t.municipio,
        a.latitude               = t.latitude,
        a.longitude              = t.longitude,
        a.causa_acidente         = t.causa_acidente,
        a.tipo_acidente          = t.tipo_acidente,
        a.classificacao_acidente = t.classificacao_acidente,
        a.classificacao_derivada = t.classificacao_derivada,
        a.fase_dia               = t.fase_dia,
        a.sentido_via            = t.sentido_via,
        a.condicao_meteorologica = t.condicao_meteorologica,
        a.tipo_pista             = t.tipo_pista,
        a.tracado_via            = t.tracado_via,
        a.area_urbana            = t.area_urbana,
        a.pessoas                = t.pessoas,
        a.mortos                 = t.mortos,
        a.feridos_leves          = t.feridos_leves,
        a.feridos_graves         = t.feridos_graves,
        a.ilesos                 = t.ilesos,
        a.ignorados              = t.ignorados,
        a.feridos                = t.feridos,
        a.veiculos               = t.veiculos,
        a.regional               = t.regional,
        a.delegacia              = t.delegacia,
        a.uop                    = t.uop,
        a.arquivo_origem         = t.arquivo_origem,
        a.dt_carga               = t.dt_carga,
        a.dt_transformacao       = t.dt_transformacao,
        a.hash_linha             = t.hash_linha,
        a.situacao               = 'ATIVO',
        a.dt_alteracao           = SYSTIMESTAMP
        WHERE a.hash_linha <> t.hash_linha
           OR a.situacao = 'REMOVIDO'

    WHEN NOT MATCHED THEN INSERT (
        id_acidente, data_acidente, hora_acidente, data_hora_acidente, dia_semana,
        uf, br, km, municipio, latitude, longitude,
        causa_acidente, tipo_acidente, classificacao_acidente, classificacao_derivada,
        fase_dia, sentido_via, condicao_meteorologica, tipo_pista, tracado_via, area_urbana,
        pessoas, mortos, feridos_leves, feridos_graves, ilesos, ignorados, feridos, veiculos,
        regional, delegacia, uop,
        arquivo_origem, dt_carga, dt_transformacao, hash_linha
    )
    VALUES (
        t.id_acidente, t.data_acidente, t.hora_acidente, t.data_hora_acidente, t.dia_semana,
        t.uf, t.br, t.km, t.municipio, t.latitude, t.longitude,
        t.causa_acidente, t.tipo_acidente, t.classificacao_acidente, t.classificacao_derivada,
        t.fase_dia, t.sentido_via, t.condicao_meteorologica, t.tipo_pista, t.tracado_via, t.area_urbana,
        t.pessoas, t.mortos, t.feridos_leves, t.feridos_graves, t.ilesos, t.ignorados, t.feridos, t.veiculos,
        t.regional, t.delegacia, t.uop,
        t.arquivo_origem, t.dt_carga, t.dt_transformacao, t.hash_linha
    );

    -- -----------------------------------------------------------------
    -- 5. Confirma e mostra o resumo
    -- -----------------------------------------------------------------
    COMMIT;

    prc_log_fim(v_id_execucao, 'SUCESSO',
                p_qtd_entrada => v_tratados,
                p_resumo      => 'novos=' || v_novos || ', alterados=' || v_alterados
                                 || ', removidos=' || v_removidos);

    DBMS_OUTPUT.PUT_LINE('Acidentes tratados: ' || v_tratados);
    DBMS_OUTPUT.PUT_LINE('Novos:              ' || v_novos);
    DBMS_OUTPUT.PUT_LINE('Alterados:          ' || v_alterados);
    DBMS_OUTPUT.PUT_LINE('Removidos:          ' || v_removidos);

EXCEPTION
    WHEN OTHERS THEN
        v_erro := SQLERRM;
        ROLLBACK;
        prc_log_fim(v_id_execucao, 'ERRO', p_mensagem_erro => v_erro);
        RAISE;
END prc_atualizar_acidentes;
/
