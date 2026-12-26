-- =====================================================================
-- 02_funcoes_apoio.sql
-- Funções reutilizáveis da transformação (regras em docs/regras_transformacao.md).
-- Executar conectado como PRF no serviço FREEPDB1, com F5.
--
--   fn_texto_limpo  -> remove espaços; NA, N/A e vazio viram NULL
--   fn_numero_br    -> converte texto com vírgula decimal em número
--   fn_inteiro      -> converte em inteiro não negativo (contagens, BR)
--
-- Em todas: valor inválido devolve NULL, em vez de dar erro.
-- =====================================================================


-- ---------------------------------------------------------------------
-- fn_texto_limpo
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_texto_limpo (p_valor IN VARCHAR2)
RETURN VARCHAR2
DETERMINISTIC
IS
    v_valor VARCHAR2(4000) := TRIM(p_valor);
BEGIN
    IF v_valor IS NULL OR v_valor IN ('NA', 'N/A') THEN
        RETURN NULL;
    END IF;

    RETURN v_valor;
END fn_texto_limpo;
/


-- ---------------------------------------------------------------------
-- fn_numero_br
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_numero_br (p_valor IN VARCHAR2)
RETURN NUMBER
DETERMINISTIC
IS
BEGIN
    -- Formato: até 15 dígitos antes da vírgula e 10 depois.
    -- (Com 6 dígitos, ids a partir de 1.000.000 seriam rejeitados no futuro.)
    RETURN TO_NUMBER(fn_texto_limpo(p_valor),
                     '999999999999999D9999999999',
                     'NLS_NUMERIC_CHARACTERS='',.''');
EXCEPTION
    WHEN VALUE_ERROR OR INVALID_NUMBER THEN
        RETURN NULL;
END fn_numero_br;
/


-- ---------------------------------------------------------------------
-- fn_inteiro
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_inteiro (p_valor IN VARCHAR2)
RETURN NUMBER
DETERMINISTIC
IS
    v_numero NUMBER;
BEGIN
    v_numero := fn_numero_br(p_valor);

    IF v_numero IS NULL OR v_numero < 0 OR v_numero <> TRUNC(v_numero) THEN
        RETURN NULL;
    END IF;

    RETURN v_numero;
END fn_inteiro;
/
