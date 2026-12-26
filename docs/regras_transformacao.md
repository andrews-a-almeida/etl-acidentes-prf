# Regras de transformação

Como cada coluna da staging (`stg_acidentes`, tudo texto) vira dado tratado.
As regras se baseiam nos problemas encontrados no [perfil dos dados](perfil_dos_dados.md).

## Princípios

1. **Converter para o tipo certo, com o formato de entrada explícito.** Nunca depender da configuração da sessão (ex.: separador decimal).
2. **Padronizar a ausência de valor como `NULL`.** A fonte usa `NA`, `N/A` e pode usar campo vazio; tudo vira `NULL`.
3. **Derivar um valor só quando a regra é certa, e registrar que foi derivado.**
4. **Rejeitar só quando a linha não pode ser usada, e nunca descartar em silêncio.** Toda linha rejeitada vai para a tabela de rejeitados com o motivo.
5. **Colunas críticas x não críticas.**
   - Crítica inválida → a linha é **rejeitada** (erro).
   - Não crítica inválida → a coluna fica `NULL`, a linha segue e o problema é **registrado** (aviso).

## Valores tratados como ausentes

Em qualquer coluna, depois de remover espaços nas pontas (`TRIM`): texto vazio, `NA` e `N/A` → `NULL`.

Categorias como `Ignorado` (condição meteorológica) e `Não Informado` (sentido da via) **não** viram `NULL`: são valores válidos da fonte, mantidos como estão.

## Regras por coluna

### Colunas críticas (inválido = rejeitar a linha)

| Coluna de origem | Coluna tratada | Tipo | Regra | Motivo da rejeição |
|---|---|---|---|---|
| `id` | `id_acidente` | `NUMBER` | Converter para número inteiro, **só com dígitos** | `ID_INVALIDO` (vazio, não numérico ou fora do formato, ex.: notação científica `6e+05`) |
| `id` | — | — | O mesmo `id` não pode aparecer mais de uma vez na staging | `ID_DUPLICADO` (todas as ocorrências são rejeitadas, para investigação) |
| `data_inversa` | `data_acidente` | `DATE` | `TO_DATE(valor, 'YYYY-MM-DD')` | `DATA_INVALIDA` |

**Decisão: ids em notação científica são rejeitados.** Dois acidentes vieram com o id em notação científica (ver item 7 do [perfil dos dados](perfil_dos_dados.md)). Seria possível convertê-los (`6e+05` = 600000), mas o `id` é uma coluna crítica, e a decisão foi **não corrigir por conta própria** um campo crítico que veio fora do formato. Os dois vão para os rejeitados com `ID_INVALIDO`. Impacto: 2 de 206.943 acidentes, nenhum com mortos. Reavaliar se o problema crescer em versões futuras.

### Momento do acidente

| Coluna de origem | Coluna tratada | Tipo | Regra | Se inválido |
|---|---|---|---|---|
| `horario` | `hora_acidente` | `VARCHAR2(8)` | Validar formato `HH24:MI:SS` | `NULL` + aviso |
| `data_inversa` + `horario` | `data_hora_acidente` | `TIMESTAMP` | Data e hora juntas, para análises por hora do dia | `NULL` se a hora for inválida (a data continua preenchida) |
| `dia_semana` | `dia_semana` | `VARCHAR2(20)` | **Recalculado a partir da data** (a data é a fonte de verdade). Se diferente do valor da fonte | Aviso `DIA_SEMANA_DIVERGENTE` |

### Local

| Coluna de origem | Coluna tratada | Tipo | Regra | Se inválido |
|---|---|---|---|---|
| `uf` | `uf` | `CHAR(2)` | Maiúsculas; deve ser uma das 27 UFs | `NULL` + aviso |
| `br` | `br` | `NUMBER(3)` | Converter para inteiro | `NULL` + aviso |
| `km` | `km` | `NUMBER(7,1)` | `TO_NUMBER` com vírgula decimal explícita | `NULL` + aviso |
| `municipio` | `municipio` | `VARCHAR2(100)` | Maiúsculas, sem espaços nas pontas | — |
| `latitude` | `latitude` | `NUMBER(13,10)` | `TO_NUMBER` com vírgula decimal; faixa válida de -34 a 6 | `NULL` + aviso |
| `longitude` | `longitude` | `NUMBER(13,10)` | `TO_NUMBER` com vírgula decimal; faixa válida de -75 a -28 (inclui ilhas como Fernando de Noronha, ver perfil dos dados) | `NULL` + aviso |

### Características do acidente

| Coluna de origem | Coluna tratada | Tipo | Regra |
|---|---|---|---|
| `causa_acidente` | `causa_acidente` | `VARCHAR2(200)` | Ausentes → `NULL` |
| `tipo_acidente` | `tipo_acidente` | `VARCHAR2(100)` | Ausentes → `NULL` |
| `fase_dia` | `fase_dia` | `VARCHAR2(30)` | Ausentes → `NULL` |
| `sentido_via` | `sentido_via` | `VARCHAR2(30)` | Ausentes → `NULL` |
| `condicao_metereologica` | `condicao_meteorologica` | `VARCHAR2(50)` | Ausentes → `NULL`. **Nome corrigido** (a fonte grafa "metereologica") |
| `tipo_pista` | `tipo_pista` | `VARCHAR2(30)` | Ausentes → `NULL` |
| `tracado_via` | `tracado_via` | `VARCHAR2(200)` | Mantido como texto (pode ter vários valores separados por `;`). A separação em uma tabela própria será decidida na modelagem |
| `uso_solo` | `area_urbana` | `CHAR(1)` | `Sim` → `S`, `Não` → `N`. **Nome mais claro**: na fonte, "uso do solo = Sim" significa área urbana |

### Classificação (valor derivado)

| Coluna de origem | Coluna tratada | Regra |
|---|---|---|
| `classificacao_acidente` | `classificacao_acidente` | Se vier preenchida, mantida. Se vier ausente, **derivada das contagens**: `mortos > 0` → `Com Vítimas Fatais`; senão `feridos > 0` → `Com Vítimas Feridas`; senão → `Sem Vítimas` |
| — | `classificacao_derivada` | `S` quando a classificação foi derivada por esta regra, `N` quando veio da fonte (rastreabilidade) |

### Contagens

| Colunas | Tipo | Regra | Se inválido |
|---|---|---|---|
| `pessoas`, `mortos`, `feridos_leves`, `feridos_graves`, `ilesos`, `ignorados`, `feridos`, `veiculos` | `NUMBER(4)` | Converter para inteiro; não pode ser negativo | `NULL` + aviso |

Checagens de consistência (geram **aviso**, não rejeição):

| Regra | Aviso |
|---|---|
| `feridos = feridos_leves + feridos_graves` | `FERIDOS_INCONSISTENTE` |
| `pessoas = mortos + feridos + ilesos + ignorados` | `PESSOAS_INCONSISTENTE` (10.890 acidentes, todos com 2 ou mais `ignorados`; investigação e decisão no item 4 do [perfil dos dados](perfil_dos_dados.md). Não é corrigido) |

### Estrutura da PRF

| Colunas | Tipo | Regra |
|---|---|---|
| `regional`, `delegacia`, `uop` | `VARCHAR2` | `N/A` → `NULL` |

### Controle

| Coluna | Regra |
|---|---|
| `arquivo_origem` | Copiada da staging (rastreabilidade até o arquivo) |
| `dt_carga` | Copiada da staging |

## Saídas da transformação

| Tabela | Conteúdo |
|---|---|
| Tabela tratada | Uma linha por acidente válido, com os tipos corretos |
| Rejeitados | Linhas que falharam em uma regra crítica: dados originais + motivo + arquivo de origem |
| Avisos | Um registro por problema não crítico: id do acidente, coluna, valor original, código do aviso |
