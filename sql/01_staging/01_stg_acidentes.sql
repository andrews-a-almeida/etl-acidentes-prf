-- =====================================================================
-- 01_stg_acidentes.sql
-- Tabela de STAGING: recebe os CSVs da PRF exatamente como vêm.
-- Executar conectado como PRF no serviço FREEPDB1.
--
-- Decisões de projeto:
--  1. Todas as colunas de dados são VARCHAR2 (texto): a staging aceita
--     qualquer valor, então uma linha "suja" nunca derruba a carga.
--     A conversão para número/data acontece depois, com regras explícitas.
--  2. Tamanhos com folga em relação ao maior valor visto no perfil dos
--     dados (docs/perfil_dos_dados.md), para aguentar valores futuros.
--  3. Tamanho em CHAR (não em BYTE): letras acentuadas ocupam mais de
--     1 byte no banco, e "Céu Claro" poderia não caber em VARCHAR2(9 BYTE).
--  4. Nomes das colunas iguais aos do arquivo (inclusive o erro de grafia
--     "metereologica"): a staging espelha a fonte; correções vêm depois.
--  5. Sem chave primária nem restrições: a staging não rejeita nada,
--     nem duplicatas. Quem valida é a etapa de transformação.
--  6. Colunas de controle (arquivo_origem, dt_carga): registram de onde
--     e quando cada linha veio, para rastrear problemas.
-- =====================================================================

CREATE TABLE stg_acidentes (
    -- Identificação e momento do acidente
    id                      VARCHAR2(20 CHAR),
    data_inversa            VARCHAR2(20 CHAR),
    dia_semana              VARCHAR2(30 CHAR),
    horario                 VARCHAR2(20 CHAR),

    -- Local
    uf                      VARCHAR2(10 CHAR),
    br                      VARCHAR2(10 CHAR),
    km                      VARCHAR2(20 CHAR),
    municipio               VARCHAR2(100 CHAR),

    -- Características do acidente
    causa_acidente          VARCHAR2(200 CHAR),
    tipo_acidente           VARCHAR2(100 CHAR),
    classificacao_acidente  VARCHAR2(50 CHAR),
    fase_dia                VARCHAR2(30 CHAR),
    sentido_via             VARCHAR2(30 CHAR),
    condicao_metereologica  VARCHAR2(50 CHAR),
    tipo_pista              VARCHAR2(30 CHAR),
    tracado_via             VARCHAR2(200 CHAR),
    uso_solo                VARCHAR2(10 CHAR),

    -- Contagens de pessoas e veículos
    pessoas                 VARCHAR2(10 CHAR),
    mortos                  VARCHAR2(10 CHAR),
    feridos_leves           VARCHAR2(10 CHAR),
    feridos_graves          VARCHAR2(10 CHAR),
    ilesos                  VARCHAR2(10 CHAR),
    ignorados               VARCHAR2(10 CHAR),
    feridos                 VARCHAR2(10 CHAR),
    veiculos                VARCHAR2(10 CHAR),

    -- Coordenadas
    latitude                VARCHAR2(30 CHAR),
    longitude               VARCHAR2(30 CHAR),

    -- Estrutura da PRF responsável
    regional                VARCHAR2(20 CHAR),
    delegacia               VARCHAR2(20 CHAR),
    uop                     VARCHAR2(30 CHAR),

    -- Controle da carga (não vêm do arquivo)
    arquivo_origem          VARCHAR2(100 CHAR),
    dt_carga                TIMESTAMP DEFAULT SYSTIMESTAMP
);

-- Documentação dentro do próprio banco
COMMENT ON TABLE  stg_acidentes                IS 'Staging: acidentes da PRF (agrupados por ocorrência), exatamente como no CSV de origem.';
COMMENT ON COLUMN stg_acidentes.id             IS 'Identificador do acidente na fonte (chave natural candidata).';
COMMENT ON COLUMN stg_acidentes.km             IS 'Quilômetro da rodovia. Texto com vírgula decimal na fonte.';
COMMENT ON COLUMN stg_acidentes.tracado_via    IS 'Pode conter vários valores separados por ";" (ex.: Aclive;Reta).';
COMMENT ON COLUMN stg_acidentes.arquivo_origem IS 'Nome do arquivo de onde a linha foi carregada.';
COMMENT ON COLUMN stg_acidentes.dt_carga       IS 'Data e hora em que a linha entrou na staging.';
