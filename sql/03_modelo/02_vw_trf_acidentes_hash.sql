-- =====================================================================
-- 02_vw_trf_acidentes_hash.sql
-- Calcula a "impressão digital" (hash) de cada acidente tratado.
-- Se qualquer valor do acidente mudar, o hash muda.
-- Executar conectado como PRF, com F5.
-- =====================================================================


-- ---------------------------------------------------------------------
-- fn_num_texto: número -> texto, sempre com ponto decimal.
-- Sem isso, o mesmo número viraria '146,1' numa sessão e '146.1' em
-- outra, e o hash mudaria sem o dado ter mudado.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_num_texto (p_numero IN NUMBER)
RETURN VARCHAR2
DETERMINISTIC
IS
BEGIN
    RETURN TO_CHAR(p_numero, 'TM9', 'NLS_NUMERIC_CHARACTERS=''.,''');
END fn_num_texto;
/


-- ---------------------------------------------------------------------
-- View: acidentes tratados + hash_linha
-- Entram no hash só as colunas de DADOS do acidente.
-- Ficam de fora as de controle (arquivo, datas de carga/transformação)
-- e as calculadas a partir de outras (dia_semana, data_hora_acidente).
-- O '|' separa os valores, para 'ab'+'c' não ser igual a 'a'+'bc'.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_trf_acidentes_hash AS
SELECT
    t.*,
    RAWTOHEX(STANDARD_HASH(
           fn_num_texto(t.id_acidente)
        || '|' || TO_CHAR(t.data_acidente, 'YYYY-MM-DD')
        || '|' || t.hora_acidente
        || '|' || t.uf
        || '|' || fn_num_texto(t.br)
        || '|' || fn_num_texto(t.km)
        || '|' || t.municipio
        || '|' || fn_num_texto(t.latitude)
        || '|' || fn_num_texto(t.longitude)
        || '|' || t.causa_acidente
        || '|' || t.tipo_acidente
        || '|' || t.classificacao_acidente
        || '|' || t.classificacao_derivada
        || '|' || t.fase_dia
        || '|' || t.sentido_via
        || '|' || t.condicao_meteorologica
        || '|' || t.tipo_pista
        || '|' || t.tracado_via
        || '|' || t.area_urbana
        || '|' || fn_num_texto(t.pessoas)
        || '|' || fn_num_texto(t.mortos)
        || '|' || fn_num_texto(t.feridos_leves)
        || '|' || fn_num_texto(t.feridos_graves)
        || '|' || fn_num_texto(t.ilesos)
        || '|' || fn_num_texto(t.ignorados)
        || '|' || fn_num_texto(t.feridos)
        || '|' || fn_num_texto(t.veiculos)
        || '|' || t.regional
        || '|' || t.delegacia
        || '|' || t.uop
    , 'MD5')) AS hash_linha
FROM trf_acidentes t;

COMMENT ON TABLE vw_trf_acidentes_hash IS 'Acidentes tratados + impressão digital (hash MD5) dos dados de cada acidente.';
