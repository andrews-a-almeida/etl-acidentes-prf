# Ingestão automática com Azure Data Factory

Um pipeline no **Azure Data Factory** baixa os 3 arquivos da PRF direto do Google Drive, descompacta no **Azure Data Lake Storage Gen2** e confere cada CSV. É a etapa que, nas versões em Oracle e em Databricks, era feita à mão.

Na primeira execução, o pipeline pegou uma versão do `datatran2026.csv` mais nova que a baixada à mão, com os acidentes de novembro. O resultado dessa atualização está em [docs/primeira_atualizacao_real.md](../docs/primeira_atualizacao_real.md).

## Arquitetura

```
Google Drive da PRF (3 zips)
  │  ls_http_gdrive (HTTP, anônimo)
  ▼
pl_baixar_prf
  └─ ParaCadaAno (ForEach, sequencial, um ano por volta)
       1. BaixarZip         Copy: baixa o zip e descompacta
       2. ConferirArquivo   Get Metadata: o CSV existe? qual o tamanho?
       3. TamanhoOk         If: menor que 10 MB → FalharArquivo (Fail)
  │  ls_adls_raw (identidade gerenciada, sem senha)
  ▼
Data Lake stetlprfaaa / contêiner raw / pasta prf
  datatran2024.csv · datatran2025.csv · datatran2026.csv
```

## Os recursos no Azure

| Recurso | Nome | Para que serve |
| --- | --- | --- |
| Grupo de recursos | `rg-etl-prf` | Junta tudo do projeto, para apagar de uma vez no fim |
| Storage account (ADLS Gen2) | `stetlprfaaa` | O Data Lake, com namespace hierárquico e redundância LRS |
| Contêiner | `raw` | Onde chegam os arquivos crus |
| Data Factory (V2) | `adf-etl-prf-aaa` | Os pipelines |

Tudo na região Brazil South.

## Os arquivos desta pasta

São os mesmos JSON que aparecem no botão **{ }** (Código) do ADF Studio.

| Arquivo | O que define |
| --- | --- |
| `linkedService/ls_http_gdrive.json` | Conexão HTTP com `https://drive.google.com/`, sem autenticação (os arquivos são públicos) |
| `linkedService/ls_adls_raw.json` | Conexão com o Data Lake. Sem chave: o ADF entra com a própria identidade gerenciada |
| `dataset/ds_http_prf_zip.json` | O zip no Drive. Parâmetro `id`; URL `uc?export=download&id=<id>`; compactação ZipDeflate |
| `dataset/ds_adls_raw_pasta.json` | A pasta `raw/prf`, destino da cópia |
| `dataset/ds_adls_raw_arquivo.json` | Um arquivo da pasta, escolhido pelo parâmetro `nome`, para a conferência |
| `pipeline/pl_baixar_prf.json` | O pipeline, com o parâmetro `arquivos` (ano e id de cada arquivo no Drive) |

## Decisões

- **Identidade gerenciada em vez de chave da conta.** O ADF recebeu só a função *Storage Blob Data Contributor* na storage account: lê e grava arquivos, mas não muda configurações. Não existe senha para vazar. É o princípio do menor privilégio, como o usuário PRF no Oracle.
- **Um dataset com parâmetro, em vez de um por ano.** Um ano novo é só uma linha a mais no parâmetro `arquivos`, como o modelo `.ctl` com a marca `{arquivo}`.
- **O link de download direto do Drive.** O link publicado pela PRF (`/file/d/<id>/view`) abre uma página. O formato `uc?export=download&id=<id>` entrega o arquivo.
- **A conferência de tamanho.** Se o Google devolver uma página em vez do arquivo, a descompactação ou a conferência falham, e o pipeline para com `ARQUIVO_INVALIDO`.
- **Sem Data Flows e sem agendamento.** As transformações ficam no Oracle e no Databricks. O ADF só busca e move os arquivos, que é o forte dele, e roda à mão.

## Resultado da primeira execução

| Atividade | 2024 | 2025 | 2026 |
| --- | --- | --- | --- |
| BaixarZip | 17s | 19s | ✅ |
| ConferirArquivo | 15s | 5s | ✅ |
| TamanhoOk | ✅ | ✅ | ✅ |
| Tamanho no Data Lake | 20,38 MiB | 20,16 MiB | 18,72 MiB |

Os arquivos de 2024 e de 2025 têm o mesmo tamanho dos baixados à mão. O de 2026 tem 1,7 MiB a mais: é a atualização mensal da PRF.

## Sobre o Fabric

A Microsoft recomenda o **Data Factory do Microsoft Fabric** para projetos novos e coloca nele os recursos novos. O Azure Data Factory continua com suporte e sem data de aposentadoria. Os conceitos (pipelines, atividades, cópia, conexões e gatilhos) são os mesmos nos dois.

## Como recriar

1. Criar o grupo de recursos, a storage account (ADLS Gen2, com namespace hierárquico), o contêiner `raw` e o Data Factory.
2. Na storage account, em **Controle de acesso (IAM)**, dar a função **Storage Blob Data Contributor** à identidade gerenciada do Data Factory.
3. No ADF Studio, criar cada recurso e colar o JSON correspondente desta pasta no editor **{ }**. Os nomes da storage account e do Data Factory são únicos no mundo, então troque `stetlprfaaa` pelo nome da sua.
4. **Publicar tudo** e rodar o pipeline com **Adicionar gatilho → Disparar agora**.
5. No fim, apagar o grupo de recursos, para nada continuar cobrando.
