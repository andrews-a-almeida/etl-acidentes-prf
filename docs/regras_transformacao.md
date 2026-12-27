# Regras de transformação

Como cada coluna da `stg_acidentes` (onde tudo entra como texto) é transformada em dado tratado.

## Princípios

1. Converter com formato de entrada explícito, sem depender da configuração da sessão.
2. Padronizar vazio, `NA` e `N/A` (após `TRIM`) como `NULL`. Categorias como `Ignorado` e `Não Informado` permanecem como estão.
3. Derivar valores apenas quando a regra for segura, registrando a derivação.
4. Nunca apagar linhas em silêncio: registros que falharem vão para a tabela de rejeitados com o motivo.
5. Coluna crítica inválida rejeita a linha. Coluna não crítica inválida vira `NULL`, a linha segue e gera aviso.

## Colunas críticas (inválido = rejeita)

* `id` -> `id_acidente` (`NUMBER`): inteiro e não negativo (validado pela `fn_inteiro`). Se vazio, não numérico ou em notação científica (`6e+05`), é rejeitado como `ID_INVALIDO`.
* `id` duplicado: se repetir na staging, todas as ocorrências vão para rejeitados como `ID_DUPLICADO`.
* `data_inversa` -> `data_acidente` (`DATE`): `TO_DATE(valor, 'YYYY-MM-DD')`. Se falhar, `DATA_INVALIDA`.

Observação sobre notação científica: os 2 ids (`6e+05` e `8e+05`) poderiam ser convertidos, mas como `id` é crítico, a opção foi não corrigir por conta própria. O impacto é de 2 em 206.943 linhas (0 mortos). O critério será reavaliado se o caso aumentar no futuro.

## Momento

* `horario` -> `hora_acidente` (`VARCHAR2(8)`): valida `HH24:MI:SS`. Se inválido, `NULL` + aviso.
* `data_inversa` + `horario` -> `data_hora_acidente` (`TIMESTAMP`): `NULL` se a hora for inválida (a data permanece).
* `dia_semana` (`VARCHAR2(20)`): recalculado pela data. Se divergir do arquivo, gera o aviso `DIA_SEMANA_DIVERGENTE`.

## Local

* `uf` (`CHAR(2)`): maiúsculas, precisa ser uma das 27 UFs. Caso contrário, `NULL` + aviso.
* `br` (`NUMBER(3)`): inteiro. Caso contrário, `NULL` + aviso.
* `km` (`NUMBER(7,1)`): `TO_NUMBER` com vírgula decimal. Caso contrário, `NULL` + aviso.
* `municipio` (`VARCHAR2(100)`): maiúsculas e `TRIM`.
* `latitude` (`NUMBER(13,10)`): vírgula decimal, entre -34 e 6. Caso contrário, `NULL` + aviso.
* `longitude` (`NUMBER(13,10)`): vírgula decimal, entre -75 e -28 (para incluir Fernando de Noronha). Caso contrário, `NULL` + aviso.

## Características

* `causa_acidente` (`VARCHAR2(200)`), `tipo_acidente` (`VARCHAR2(100)`), `fase_dia` (`VARCHAR2(30)`), `sentido_via` (`VARCHAR2(30)`), `tipo_pista` (`VARCHAR2(30)`): ausentes viram `NULL`.
* `condicao_metereologica` -> `condicao_meteorologica` (`VARCHAR2(50)`): ausentes viram `NULL` e o nome é corrigido.
* `tracado_via` (`VARCHAR2(200)`): mantido como texto (com `;`). A separação em outra tabela fica para a modelagem.
* `uso_solo` -> `area_urbana` (`CHAR(1)`): `Sim` vira `S`, `Não` vira `N`.

## Classificação

* `classificacao_acidente`: se preenchida, é mantida. Se vazia, é calculada: `mortos > 0` -> `Com Vítimas Fatais`; senão `feridos > 0` -> `Com Vítimas Feridas`; senão -> `Sem Vítimas`.
* `classificacao_derivada`: `S` se calculada, `N` se veio da fonte.

## Contagens

* `pessoas`, `mortos`, `feridos_leves`, `feridos_graves`, `ilesos`, `ignorados`, `feridos`, `veiculos` (`NUMBER(4)`): inteiro, não negativo. Se inválido, `NULL` + aviso.
* Consistência (gera aviso, não rejeita):
  * `feridos = feridos_leves + feridos_graves` -> `FERIDOS_INCONSISTENTE`
  * `pessoas = mortos + feridos + ilesos + ignorados` -> `PESSOAS_INCONSISTENTE` (não corrigido; 10.890 casos)

## Estrutura da PRF e controle

* `regional`, `delegacia`, `uop`: `N/A` vira `NULL`.
* `arquivo_origem` e `dt_carga`: copiadas da staging.

## Saídas

* Tabela tratada: 1 linha por acidente válido, já tipada.
* Rejeitados: dados originais, motivo e arquivo de origem.
* Avisos: id do acidente, coluna, valor original e código do aviso.
