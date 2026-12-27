# Pipeline ETL: Acidentes nas Rodovias Federais (PRF) em Oracle

Pipeline que pega os dados abertos de acidentes da Polícia Rodoviária Federal (PRF), carrega no **Oracle**, aplica regras de limpeza e validação em **PL/SQL** e **registra o que muda a cada atualização mensal** da fonte.

O foco aqui é a **engenharia da carga**: staging, transformação, carga incremental, controle de execuções, rejeitados e checagens de qualidade, não apenas a análise final.

## Por que este projeto

A PRF publica os acidentes em arquivos CSV atualizados todo mês, e arquivos de anos anteriores também recebem correções depois de publicados. Isso traz problemas reais de engenharia de dados:

- Como recarregar a base **sem duplicar** registros?
- Como saber **o que mudou** entre uma versão e outra (novos, corrigidos ou removidos)?
- Como **isolar linhas com erro** sem parar a carga inteira?

## Arquitetura

```
CSV da PRF
  │  SQL*Loader (python/carga_staging.py)
  ▼
stg_acidentes            tudo como texto, uma linha por linha do arquivo
  │  PL/SQL: prc_transformar_acidentes
  ├──► trf_rejeitados    linhas com id ou data inválidos + motivo
  ├──► trf_avisos        problemas não críticos (a linha segue)
  ▼
trf_acidentes            tipos corretos, uma linha por acidente
  │  PL/SQL: prc_atualizar_acidentes (hash + MERGE)
  ├──► acidentes_historico   versões antigas (alterados e removidos)
  ▼
acidentes                versão atual de cada acidente

ctl_execucoes        registra início, fim, números e status de cada etapa
python/pipeline.py   roda tudo, com checagens de arquivos, volume e reconciliação
```

## Stack

- **Oracle AI Database 26ai Free:** banco de dados local.
- **SQL / PL/SQL:** DDL, DML, MERGE, procedures de carga e tratamento de exceções.
- **Python:** orquestração e checagens de qualidade dos dados.
- **Databricks Free Edition (PySpark + Delta Lake):** o mesmo pipeline em arquitetura medalhão, como segunda versão.
- **Azure Data Factory + Data Lake Storage Gen2:** download automático dos arquivos da PRF, com conferência de cada CSV.
- **Git / GitHub:** versionamento.
- **VS Code + Oracle SQL Developer Extension:** desenvolvimento.

## Estrutura do repositório

```
azure/                pipeline do Azure Data Factory, conexões e datasets em JSON
databricks/           versão em PySpark: notebooks bronze, silver e gold
data/
  raw/                arquivos originais da PRF (não versionados, ver abaixo)
  rejected/           saídas de linhas rejeitadas
docs/                 perfil dos dados, regras de transformação, histórico, incidentes e diário
python/               scripts de carga, orquestração e checagem de qualidade
sql/
  00_setup/           usuário do projeto e controle de execuções
  01_staging/         tabela que recebe os dados crus e modelo do SQL*Loader
  02_transformacao/   tabelas trf_*, funções, view e procedure da transformação
  03_modelo/          tabela final, histórico e procedure com MERGE
```

## Dados

- **Fonte:** [Dados Abertos da PRF](https://www.gov.br/prf/pt-br/acesso-a-informacao/dados-abertos/dados-abertos-da-prf), acidentes **agrupados por ocorrência** (uma linha por acidente).
- **Período:** 2024, 2025 e 2026 (parcial).
- **Dicionário de dados:** publicado pela PRF na seção de dados abertos.

Os arquivos não são versionados aqui por serem públicos e grandes. Para reproduzir, basta baixar `datatran2024.zip`, `datatran2025.zip` e `datatran2026.zip` no link acima e salvar em `data/raw/`.

O perfil inicial dos dados, com os problemas encontrados, está em [docs/perfil_dos_dados.md](docs/perfil_dos_dados.md).

## Resultados

- **206.943** linhas carregadas dos 3 arquivos.
- **206.941** acidentes tratados e **2** rejeitados (ids em notação científica, `6e+05` e `8e+05`).
- **10.890** avisos, todos de `pessoas` que não fecha com a soma das vítimas ([investigação](docs/perfil_dos_dados.md)).
- Reconciliação batendo: staging = tratados + rejeitados, e ativos na tabela final = tratados.
- Carga incremental testada: a segunda execução sem mudanças dá 0 novos, 0 alterados e 0 removidos ([testes](docs/historico_de_mudancas.md)).
- 2 falhas simuladas (staging vazia e arquivo faltando), as duas barradas antes de afetar a tabela final ([relatório](docs/relatorio_incidentes.md)).

## Etapas

- [x] Ambiente: Oracle Free local e usuário dedicado (`sql/00_setup`)
- [x] Perfil inicial dos dados ([docs/perfil_dos_dados.md](docs/perfil_dos_dados.md))
- [x] Tabela de staging (`sql/01_staging/01_stg_acidentes.sql`)
- [x] Carga da staging com SQL*Loader automatizada em Python (`python/carga_staging.py`)
- [x] Regras de transformação documentadas ([docs/regras_transformacao.md](docs/regras_transformacao.md))
- [x] Transformação em PL/SQL: funções, view de validação e procedure com rejeitados e avisos (`sql/02_transformacao`)
- [x] Tabela final `acidentes` com carga incremental (MERGE) e histórico (`sql/03_modelo`, ver [docs/historico_de_mudancas.md](docs/historico_de_mudancas.md))
- [x] Log de execuções em `ctl_execucoes` (`sql/00_setup/02_controle_execucoes.sql`)
- [x] Pipeline completo por um único comando, com checagem de arquivos, volume e reconciliação (`python/pipeline.py`)
- [x] Simulação de falhas e relatório ([docs/relatorio_incidentes.md](docs/relatorio_incidentes.md))
- [x] Diário do projeto ([docs/diario.md](docs/diario.md))
- [x] Versão em Databricks (PySpark), com os mesmos resultados ([databricks/README.md](databricks/README.md))
- [x] Download automático com Azure Data Factory ([azure/README.md](azure/README.md))
- [x] Primeira atualização real da PRF investigada ([docs/primeira_atualizacao_real.md](docs/primeira_atualizacao_real.md))

## Versão em Databricks

O mesmo pipeline foi refeito em PySpark no Databricks, com tabelas Delta em arquitetura medalhão (bronze, silver e gold) e um Job que roda as três etapas em sequência. Os números batem com a versão em Oracle. A comparação entre as duas, os testes e o passo a passo estão em [databricks/README.md](databricks/README.md).

## Ingestão com Azure Data Factory

Um pipeline no Azure Data Factory baixa os 3 zips da PRF direto do Google Drive, descompacta no Data Lake e confere o tamanho de cada CSV. O ADF entra no Data Lake com identidade gerenciada, sem senha. Os JSON do pipeline, das conexões e dos datasets estão em [azure/](azure/README.md).

Na primeira execução, ele trouxe uma versão mais nova do arquivo de 2026. Passando pelo Oracle, ela gerou 6.410 novos, 7 alterados e 233 removidos, e a investigação mostrou que a PRF trocou o id de pelo menos 219 acidentes e corrigiu 7 ([docs/primeira_atualizacao_real.md](docs/primeira_atualizacao_real.md)).

## Como rodar

Pré-requisitos: Oracle Database (testado no Oracle AI Database 26ai Free), Python 3.10+ e SQL*Loader (`sqlldr`), que já vem com o Oracle.

**Preparação (apenas na primeira vez):**

1. Criar o usuário do projeto com `sql/00_setup/01_criar_usuario_prf.sql` (como SYSTEM).
2. Como usuário PRF, rodar os scripts de `sql/` nesta ordem: `00_setup/02`, `01_staging/01`, `02_transformacao/01` a `04` e `03_modelo/01` a `03`.
3. Baixar os CSVs da PRF e descompactar em `data/raw/`.
4. Instalar o driver do Oracle para Python: `python -m pip install oracledb`.

**Execução:**

```
python python/pipeline.py
```

O script confere os arquivos esperados, carrega a staging, checa o volume, transforma os dados, atualiza a tabela final e faz a reconciliação. Uma etapa só roda se a anterior der certo, e tudo fica registrado na `ctl_execucoes`.

## Autor

Andrews Almeida
