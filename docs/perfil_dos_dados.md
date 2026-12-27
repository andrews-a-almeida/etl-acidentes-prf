# Perfil inicial dos dados

Análise feita antes da construção do pipeline para entender o formato dos arquivos e os problemas que a carga precisa tratar.

**Arquivos:** `datatran2024.csv`, `datatran2025.csv` e `datatran2026.csv` (um registro por ocorrência).

## Volume

* `datatran2024.csv`: 73.202 acidentes (01/01/2024 a 31/12/2024)
* `datatran2025.csv`: 72.529 acidentes (01/01/2025 a 31/12/2025)
* `datatran2026.csv`: 61.212 acidentes (01/01/2026 a 31/10/2026, parcial)
* Total: 206.943 acidentes

Os três arquivos têm as mesmas 30 colunas. A coluna `id` não se repete dentro de um arquivo nem entre anos, servindo como chave natural.

## Formato do arquivo

* Separador: `;`
* Codificação: ISO-8859-1 (latin-1). Ler em UTF-8 quebra os acentos (`Céu Claro` vira `CÃ©u Claro`).
* Quebra de linha: CRLF (padrão Windows).
* Textos: entre aspas duplas.
* Decimais: vírgula (`146,1`, `-20,0240733`). Requer conversão em `km`, `latitude` e `longitude`.
* Data (`data_inversa`): `AAAA-MM-DD`, convertida com `TO_DATE(..., 'YYYY-MM-DD')`.
* Hora: `HH:MM:SS`, consistente em todas as linhas.

## Problemas encontrados

### 1. Separador dentro do valor

Em 53.299 linhas, `tracado_via` tem mais de um valor separado por `;` (ex.: `"Aclive;Reta"`). Como o campo vem entre aspas, um leitor que respeita aspas lê corretamente; um que apenas corta no `;` desalinha as colunas. Na modelagem, ainda será decidido se o campo continua como texto ou vira uma tabela separada.

### 2. Nulos escritos como texto

O arquivo não deixa campos vazios; a ausência de valor é registrada de formas diferentes:

* `classificacao_acidente`: `NA` (1 em 2024, 1 em 2025, 1 em 2026)
* `regional`: `N/A` (0 em 2024, 2 em 2025, 0 em 2026)
* `delegacia`: `N/A` (37 em 2024, 22 em 2025, 14 em 2026)
* `uop`: `N/A` (71 em 2024, 38 em 2025, 34 em 2026)

Valores como `Ignorado` (`condicao_metereologica`) e `Não Informado` (`sentido_via`) são válidos na fonte. Eles são mantidos como estão e tratados como desconhecidos nas análises.

### 3. Classificação ausente que pode ser deduzida

Três acidentes vieram com `classificacao_acidente = NA`, um em cada ano. O valor pode ser derivado a partir das contagens de vítimas. Dois deles (`652519`, de 2025, e `742921`, de 2026) registram 1 morto e, pela regra da base, deveriam ser `Com Vítimas Fatais`. O terceiro (`571789`, de 2024) não tem vítimas e fica como `Sem Vítimas`.

### 4. Soma de pessoas não fecha

`feridos = feridos_leves + feridos_graves` bate em todas as linhas. Já `pessoas = mortos + feridos + ilesos + ignorados` não fecha em 10.890 linhas (5,3%).

Análise sobre os 206.941 acidentes tratados:

* 0 ignorados: 150.271 acidentes, 0 erros
* 1 ignorado: 40.996 acidentes, 0 erros
* 2 ignorados: 10.060 acidentes, 5.987 erros
* 3 ignorados: 3.869 acidentes, 3.332 erros
* 4 ignorados: 950 acidentes, 839 erros
* Acima disso, a proporção só aumenta.

O problema ocorre apenas com 2 ou mais ignorados, e `pessoas` é sempre menor que a soma. A hipótese de que a fonte conta todos os ignorados como 1 só (`mortos + feridos + ilesos + 1`) acerta 97,2% dos casos, mas não é exata.

Decisão: não corrigir o dado (isso inventaria informação). A linha segue com o aviso `PESSOAS_INCONSISTENTE`. Nas análises, recomenda-se não usar `pessoas`, mas somar `mortos`, `feridos` e `ilesos`. A definição exata será conferida posteriormente no dicionário de dados da PRF.

### 5. Coordenada válida barrada por regra estreita

Uma checagem simples (latitude -34 a 6, longitude -74 a -34) apontou 1 linha fora do Brasil. Na conferência, tratava-se de Fernando de Noronha (PE), longitude -32,4. O dado está correto; a regra é que estava restrita demais.

### 6. Arquivo antigo ainda muda

O `datatran2024.csv` dentro do zip tem data de 23/09/2026. Isso mostra que anos anteriores continuam sendo revisados, o que justifica o uso de `MERGE` e histórico.

### 7. Ids em notação científica

Dois ids vieram como `6e+05` (2024, São José dos Pinhais/PR) e `8e+05` (2026, Guarapuava/PR), ambos com 0 mortos. Provavelmente o exportador do CSV grava números redondos nesse formato.

O problema não apareceu no perfil inicial porque `id` foi lido como texto. Ele só foi identificado na transformação pela função estrita (`fn_inteiro`). Uma validação comum (`VALIDATE_CONVERSION(id AS NUMBER)`) deixava passar.

## Cardinalidade das categóricas

* `causa_acidente`: 70 valores
* `tipo_acidente`: 17 valores
* `municipio`: 2.008 valores
* `fase_dia`: 4 valores
* `tipo_pista`: 3 valores
* `condicao_metereologica`: 10 valores (grafia incorreta na fonte; corrigida para `condicao_meteorologica` na tabela final)
