# Versão em Databricks (PySpark)

O mesmo pipeline do projeto principal, refeito no **Databricks Free Edition** com **PySpark** e tabelas **Delta**. As regras de transformação são as mesmas de [docs/regras_transformacao.md](../docs/regras_transformacao.md), e os resultados batem com a versão em Oracle.

## Arquitetura medalhão

```
Volume workspace.prf.raw          os 3 CSVs da PRF, enviados manualmente
  │  01_bronze.py
  ▼
bronze_acidentes                  tudo como texto, uma linha por linha do arquivo
  │  02_silver.py
  ├──► silver_rejeitados          linhas com id ou data inválidos + motivo
  ├──► silver_avisos              problemas não críticos (a linha segue)
  ▼
silver_acidentes                  tipos corretos, uma linha por acidente
  │  03_gold.py (hash + MERGE)
  ├──► gold_acidentes_historico   versões antigas (alterados e removidos)
  ▼
gold_acidentes                    versão atual de cada acidente

Job etl-acidentes-prf: bronze → silver → gold, cada tarefa só roda se a anterior der certo
```

## Oracle × Databricks

| Etapa | Oracle | Databricks |
| --- | --- | --- |
| Arquivos de entrada | Pasta `data/raw` | Volume `workspace.prf.raw` |
| Carga crua | SQL*Loader + `.ctl` | `spark.read.csv` com `sep`, `quote` e `encoding` |
| Staging / Bronze | `stg_acidentes`, `TRUNCATE` + recarga | `bronze_acidentes`, `mode("overwrite")` |
| Funções de limpeza | Funções PL/SQL (`fn_numero_br` com máscara) | Funções Python que montam expressões (`numero_br` com expressão regular) |
| Validação | View com `CASE` e `COUNT(*) OVER` | `F.when` e `Window.partitionBy` |
| Avisos | 11 `SELECT` com `UNION ALL` e `UNPIVOT` | Lista de regras + `reduce(unionByName)` |
| Hash | `STANDARD_HASH` + `fn_num_texto` | `F.md5` + `coalesce` (o `concat_ws` pula `NULL`) |
| Carga incremental | `MERGE` + `UPDATE` separado para removidos | Um só `MERGE` com `WHEN NOT MATCHED BY SOURCE` |
| Transações | Um `COMMIT` para a etapa inteira | Cada gravação é uma transação; a reconciliação pega gravação pela metade |
| Desfazer um erro | Recarregar os dados | Viagem no tempo: `VERSION AS OF` e `RESTORE TABLE` |
| Orquestração | `python/pipeline.py` | Job com 3 tarefas dependentes |
| Log de execuções | Tabela `ctl_execucoes` | Histórico de execuções do Job e `DESCRIBE HISTORY` de cada tabela |
| Linhagem | Documentada à mão | Registrada automaticamente pelo Unity Catalog |

## Checagens (as mesmas do `pipeline.py`)

- **Arquivos esperados:** o `01_bronze` para se faltar algum dos 3 CSVs, e lê só esses 3.
- **Volume:** o `01_bronze` não grava se o total cair mais de 5% em relação à Bronze anterior.
- **Tabela vazia:** o `03_gold` para se a Silver estiver vazia.
- **Trava de 5%:** o `03_gold` para se mais de 5% dos ativos sumirem de uma vez.
- **Reconciliação:** Bronze = tratados + rejeitados (`02_silver`) e ativos na Gold = Silver (`03_gold`).

Toda checagem que falha usa `raise`, para o Job marcar a tarefa como falha e não rodar as seguintes.

## Resultados

| | Oracle | Databricks |
| --- | --- | --- |
| Linhas carregadas | 206.943 | 206.943 |
| Tratados | 206.941 | 206.941 |
| Rejeitados | 2 (`ID_INVALIDO`) | 2 (`ID_INVALIDO`) |
| Classificações derivadas | 3 | 3 |
| Mortos | 17.346 | 17.346 |
| Avisos | 10.890 | 10.890 |

Testes feitos na Gold:

- **Primeira carga:** 206.941 novos.
- **Segunda carga sem mudanças:** 0 novos, 0 alterados, 0 removidos, e 0 linhas afetadas no `MERGE`.
- **Simulação (1 alterado, 1 removido, 1 novo):** 1, 1 e 1. O histórico guardou a versão antiga, e o removido ficou marcado como `REMOVIDO`. O teste foi desfeito com `RESTORE TABLE`.
- **Job completo:** as 3 tarefas em sequência, em cerca de 2 minutos.
- **Atualização real da PRF:** com o `datatran2026.csv` novo baixado pelo Azure Data Factory, a Gold deu 6.410 novos, 7 alterados e 233 removidos, os mesmos números da versão em Oracle ([docs/primeira_atualizacao_real.md](../docs/primeira_atualizacao_real.md)).

## Diferença encontrada no perfil

A checagem de alinhamento das colunas (`uop` sempre começa com `UOP`) apontou 38 linhas fora do padrão. Não eram colunas puladas: a delegacia dessas linhas estava certa. Eram uma unidade de Pernambuco escrita de dois jeitos, `NPF-DEL02-PE` (24 linhas em 2024) e `NPF/DEL02-PE` (14 em 2025). A regra de checagem estava estreita demais, e o dado está correto.

## Limitação conhecida

Na Gold, o histórico e o `MERGE` são duas transações. Se o `MERGE` falhar depois que o histórico foi gravado, rodar de novo duplica as linhas do histórico. Nesse caso, a correção é voltar o histórico com `RESTORE TABLE ... TO VERSION AS OF ...` antes de rodar de novo.

## Como rodar

1. Criar uma conta no [Databricks Free Edition](https://login.databricks.com/?dbx_source=docs&intent=CE_SIGN_UP).
2. No SQL Editor:

   ```sql
   CREATE SCHEMA IF NOT EXISTS workspace.prf;
   CREATE VOLUME IF NOT EXISTS workspace.prf.raw;
   ```

3. Enviar `datatran2024.csv`, `datatran2025.csv` e `datatran2026.csv` para o volume `raw` (Catalog → `workspace` → `prf` → `raw` → Upload to this volume). Não criar tabela no upload.
4. Importar os 3 arquivos `.py` desta pasta como notebooks (Workspace → Import).
5. Criar um Job com 3 tarefas de notebook, `bronze` → `silver` → `gold`, cada uma dependendo da anterior, com compute Serverless, e clicar em Run now.
