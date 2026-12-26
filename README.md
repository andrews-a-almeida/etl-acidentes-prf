# Pipeline ETL – Acidentes nas Rodovias Federais (PRF) em Oracle

> 🚧 **Projeto em construção.** Este README é atualizado a cada etapa concluída.

Pipeline de dados que extrai os dados abertos de acidentes da Polícia Rodoviária Federal (PRF), carrega em um banco **Oracle**, aplica regras de limpeza e validação em **PL/SQL** e **monitora o que muda a cada atualização mensal** da fonte.

O foco do projeto é a **engenharia da carga**: staging, transformação, carga incremental, registro de execuções, tratamento de linhas rejeitadas e checagens de qualidade. Não é só a análise final.

---

## Por que este projeto

A PRF publica os acidentes em arquivos CSV que são **atualizados todo mês**, e os arquivos de anos anteriores também são revisados depois de publicados. Isso cria um problema real de engenharia de dados:

- Como recarregar a fonte **sem duplicar** registros?
- Como saber **o que mudou** entre uma versão e outra (acidentes novos, corrigidos ou removidos)?
- Como **detectar e isolar** linhas com problema sem interromper a carga inteira?

## Arquitetura (planejada)

```
CSV da PRF (zip)
   │
   ▼
[STAGING]       tabelas cruas, tudo como texto, uma linha por linha do arquivo
   │  PL/SQL: limpeza, conversão de tipos, validação
   ├──────────► [REJEITADOS]  linhas inválidas + motivo da rejeição
   ▼
[MODELO FINAL]  fato_acidente + dimensões (data, local, causa, tipo...)
   │  MERGE: carga incremental
   ├──────────► [AUDITORIA]   o que entrou, mudou ou saiu em cada versão
   ▼
[CONTROLE DE CARGA]  início, fim, linhas lidas/carregadas/rejeitadas, status
   │
   ▼
Python: checagens de qualidade pós-carga + relatório
```

## Stack

| Ferramenta | Uso |
|---|---|
| Oracle AI Database 26ai Free | Banco de dados (local) |
| SQL / PL/SQL | DDL, DML, `MERGE`, procedures de carga e tratamento de exceções |
| Python | Checagens de qualidade de dados |
| Git / GitHub | Versionamento |
| VS Code + Oracle SQL Developer Extension | Desenvolvimento |

## Estrutura do repositório

```
├── data/
│   ├── raw/          # arquivos originais da PRF (não versionados, ver abaixo)
│   └── rejected/     # saídas de linhas rejeitadas
├── docs/             # perfil dos dados, regras de transformação, relatórios de incidente
├── python/           # scripts de checagem de qualidade
└── sql/
    ├── 00_setup/     # usuário do projeto e controle de execuções
    ├── 01_staging/   # tabelas que recebem os dados crus
    ├── 02_transformacao/  # tabelas trf_*, funções, view e procedure da transformação
    └── 03_modelo/    # tabela final, histórico e procedure com MERGE
```

## Dados

- **Fonte:** [Dados Abertos da PRF](https://www.gov.br/prf/pt-br/acesso-a-informacao/dados-abertos/dados-abertos-da-prf), acidentes **agrupados por ocorrência** (uma linha por acidente).
- **Período usado:** 2024, 2025 e 2026 (parcial).
- **Dicionário de dados:** publicado pela PRF na seção de dados abertos.

Os arquivos de dados **não são versionados** neste repositório, porque são grandes e públicos. Para reproduzir, baixe os arquivos `datatran2024.zip`, `datatran2025.zip` e `datatran2026.zip` no link acima e coloque-os em `data/raw/`.

O perfil inicial dos dados, com os problemas de qualidade encontrados, está em [`docs/perfil_dos_dados.md`](docs/perfil_dos_dados.md).

## Etapas

- [x] Ambiente: Oracle Free local, usuário dedicado (`sql/00_setup`)
- [x] Perfil inicial dos dados (`docs/perfil_dos_dados.md`)
- [x] Tabela de staging (`sql/01_staging/01_stg_acidentes.sql`)
- [x] Carga da staging com SQL\*Loader, automatizada em Python (`python/carga_staging.py`)
- [x] Regras de transformação documentadas (`docs/regras_transformacao.md`)
- [x] Transformação em PL/SQL: funções de apoio, view de validação e procedure com rejeitados e avisos (`sql/02_transformacao`)
- [x] Tabela final `acidentes` com carga incremental (`MERGE`) e histórico de mudanças (`sql/03_modelo`, ver [`docs/historico_de_mudancas.md`](docs/historico_de_mudancas.md))
- [x] Registro de cada execução em `ctl_execucoes` (`sql/00_setup/02_controle_execucoes.sql`)
- [ ] Checagens de qualidade em Python
- [x] Simulação de falhas + relatório (`docs/relatorio_incidentes.md`)
- [ ] Versão em Databricks (PySpark)

## Como rodar

Pré-requisitos: Oracle Database (testado no Oracle AI Database 26ai Free), Python 3.10+ e o SQL\*Loader (`sqlldr`), que vem com o Oracle.

1. Crie o usuário do projeto com `sql/00_setup/01_criar_usuario_prf.sql` (como SYSTEM) e depois o controle de execuções com `sql/00_setup/02_controle_execucoes.sql` (como PRF).
2. Crie a staging com `sql/01_staging/01_stg_acidentes.sql` (como PRF).
3. Baixe os CSVs da PRF e descompacte em `data/raw/`.
4. Instale a biblioteca do Oracle para Python: `python -m pip install oracledb`.
5. Rode a carga: `python python/carga_staging.py` (a senha do PRF é pedida no terminal).
6. Crie os objetos da transformação, em ordem, com os scripts de `sql/02_transformacao/` (como PRF).
7. Rode a transformação: `EXEC prc_transformar_acidentes;` (como PRF).
8. Crie os objetos do modelo, em ordem, com os scripts de `sql/03_modelo/` (como PRF).
9. Atualize a tabela final: `EXEC prc_atualizar_acidentes;` (como PRF).

A carga é **idempotente**: a cada execução a staging é esvaziada e todos os arquivos de `data/raw/` são recarregados, então rodar duas vezes não duplica dados. Para cada arquivo, o SQL\*Loader grava um log em `logs/` e as linhas rejeitadas em `data/rejected/`.

## Autor

Andrews Almeida
