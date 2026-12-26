# Perfil inicial dos dados

Análise feita antes de construir o pipeline, para entender o formato dos arquivos e os problemas de qualidade que as regras de carga vão precisar tratar.

**Arquivos analisados:** `datatran2024.csv`, `datatran2025.csv`, `datatran2026.csv` (acidentes agrupados por ocorrência).

## Volume

| Arquivo | Linhas (acidentes) | Período |
|---|---|---|
| datatran2024.csv | 73.202 | 01/01/2024 a 31/12/2024 |
| datatran2025.csv | 72.529 | 01/01/2025 a 31/12/2025 |
| datatran2026.csv | 61.212 | 01/01/2026 a 31/10/2026 (parcial) |
| **Total** | **206.943** | |

- 30 colunas, iguais nos três arquivos.
- A coluna `id` é única dentro de cada arquivo e entre os arquivos (nenhum id repetido). Ela é a candidata a chave natural do acidente.

## Formato do arquivo

| Característica | Valor | Impacto na carga |
|---|---|---|
| Separador | `;` (ponto e vírgula) | Configurar o leitor com `;` |
| Codificação | ISO-8859-1 (latin-1) | Ler como UTF-8 corrompe acentos (`Céu Claro` vira `CÃ©u Claro`) |
| Quebra de linha | CRLF (padrão Windows) | |
| Textos | Entre aspas duplas | |
| Decimais | Vírgula (`146,1`, `-20,0240733`) | `km`, `latitude` e `longitude` precisam de conversão para número |
| Data | `AAAA-MM-DD` (`data_inversa`) | Converter com `TO_DATE(..., 'YYYY-MM-DD')` |
| Hora | `HH:MM:SS` | Formato consistente em todas as linhas |

## Problemas de qualidade encontrados

### 1. Separador dentro do valor
A coluna `tracado_via` pode ter **vários valores separados por `;`**, o mesmo caractere usado como separador de colunas (ex.: `"Aclive;Reta"`). Isso acontece em **53.299 linhas**. O valor está entre aspas, então um leitor que respeita aspas funciona. Um leitor que só "corta no `;`" desalinha as colunas.

Além disso, é um **atributo multivalorado**: um acidente pode ter mais de um tipo de traçado. Isso pede uma decisão de modelagem (manter como texto ou criar uma tabela de relacionamento).

### 2. Valores nulos escritos como texto
O arquivo não deixa campos vazios. A ausência de valor vem escrita de formas diferentes:

| Coluna | Valor usado como nulo | 2024 | 2025 | 2026 |
|---|---|---|---|---|
| `classificacao_acidente` | `NA` | 1 | 1 | 1 |
| `regional` | `N/A` | 0 | 2 | 0 |
| `delegacia` | `N/A` | 37 | 22 | 14 |
| `uop` | `N/A` | 71 | 38 | 34 |

Existem também categorias que significam "sem informação", como `Ignorado` (em `condicao_metereologica`) e `Não Informado` (em `sentido_via`). Elas são valores válidos da fonte e devem ser mantidas, mas tratadas como desconhecido nas análises.

### 3. Classificação ausente, mas dedutível
O acidente `id = 742921` (2026) tem `classificacao_acidente = NA`, mas registra **1 morto**. Pela regra da própria base, ele deveria ser `Com Vítimas Fatais`. A classificação pode ser **derivada** das contagens de vítimas, e isso vira uma regra de transformação documentada.

### 4. Soma de pessoas inconsistente
- `feridos = feridos_leves + feridos_graves` vale em **todas** as linhas.
- `pessoas = mortos + feridos + ilesos + ignorados` **não vale em 10.890 linhas** (5,3%).

**Investigação (feita na transformação, sobre os 206.941 acidentes tratados):**

| `ignorados` | Acidentes | Inconsistentes |
|---|---|---|
| 0 | 150.271 | 0 |
| 1 | 40.996 | 0 |
| 2 | 10.060 | 5.987 |
| 3 | 3.869 | 3.332 |
| 4 | 950 | 839 |
| ... | ... | (a proporção cresce com o número de ignorados) |

- A inconsistência **nunca** acontece com 0 ou 1 ignorado e só aparece a partir de **2**.
- Nos casos inconsistentes, `pessoas` é **sempre menor** que a soma, nunca maior.
- Hipótese testada: no total de `pessoas`, todos os ignorados de um acidente contam como **um só** (`pessoas = mortos + feridos + ilesos + 1 se houver ignorados`). A fórmula acerta **97,2%** dos acidentes: forte, mas não exata.

**Conclusão:** o problema não é aleatório; está na forma como a fonte conta os `ignorados` quando há dois ou mais. **Decisão:** nada é corrigido (corrigir com base numa hipótese inventaria dados); a linha segue com o aviso `PESSOAS_INCONSISTENTE`. **Recomendação para análises:** não usar `pessoas` como total de envolvidos; usar `mortos`, `feridos` e `ilesos`, que são consistentes. **Próximo passo:** confirmar a definição de `pessoas` e `ignorados` no dicionário de dados da PRF.

### 5. Coordenada "fora do Brasil" que é válida
Uma checagem simples de limites (latitude entre -34 e 6, longitude entre -74 e -34) acusou 1 linha fora do Brasil. Ao conferir, é um acidente em **Fernando de Noronha (PE)**, com longitude -32,4. A coordenada está **correta**, e a regra de validação é que estava estreita demais.

Lição registrada: uma regra de qualidade precisa ser validada contra os dados antes de virar critério de rejeição.

### 6. A fonte é revisada depois de publicada
O arquivo `datatran2024.csv` dentro do zip está datado de **23/09/2026**, quase dois anos depois do fim do ano de referência. Ou seja, **anos anteriores continuam sendo atualizados**. Isso justifica a carga incremental com `MERGE` e a auditoria de mudanças entre versões.

### 7. Ids em notação científica (encontrado na transformação)
Dois ids vieram escritos em **notação científica**: `6e+05` (2024, São José dos Pinhais/PR) e `8e+05` (2026, Guarapuava/PR), que representam 600000 e 800000. Provavelmente a ferramenta que gera o CSV escreve números "redondos" nesse formato. Os dois têm 0 mortos.

Este problema **não apareceu neste perfil inicial**: a checagem leu o `id` como texto e não validou o formato. Ele foi revelado pela regra de conversão com formato explícito da transformação (`fn_inteiro`), enquanto uma conversão sem formato (`VALIDATE_CONVERSION(id AS NUMBER)`) aceitava a notação científica e indicava zero problemas.

Lição registrada: validar com o **formato explícito esperado** revela problemas que uma conversão permissiva esconde.

## Cardinalidade das colunas categóricas

| Coluna | Valores distintos |
|---|---|
| `causa_acidente` | 70 |
| `tipo_acidente` | 17 |
| `municipio` | 2.008 |
| `fase_dia` | 4 |
| `tipo_pista` | 3 |
| `condicao_metereologica` | 10 |

O nome da coluna `condicao_metereologica` vem com erro de grafia na fonte ("metereologica"). No modelo final, o nome será corrigido para `condicao_meteorologica`, mantendo o original na staging.
