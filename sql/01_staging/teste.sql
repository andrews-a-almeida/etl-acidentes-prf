SELECT id, data_inversa, municipio, arquivo_origem, motivo_rejeicao
FROM vw_stg_acidentes_validacao
WHERE motivo_rejeicao IS NOT NULL;