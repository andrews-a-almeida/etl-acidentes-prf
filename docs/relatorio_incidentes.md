# Relatório de incidentes

Duas falhas comuns foram simuladas para testar as travas do pipeline. Todos os registros estão na `ctl_execucoes`.

## Incidente 1: staging vazia

A staging foi esvaziada (`TRUNCATE`) sem nova carga (situação que já havia ocorrido por erro de codificação).

A transformação verifica no início se a staging tem linhas. Como não havia, parou com `ORA-20001: Staging vazia` e gravou o erro na `ctl_execucoes`. Como a checagem ocorre antes de apagar as tabelas tratadas, os 206.941 acidentes permaneceram intactos.

## Incidente 2: arquivo faltando

O arquivo de 2025 foi renomeado, fazendo a carga subir apenas 2024 e 2026 (134.414 linhas em vez de 206.943).

A carga e a transformação passaram porque não validavam quais arquivos eram esperados. A atualização da tabela final barrou o processo: como 72.529 acidentes (35%) sumiriam de uma vez e o limite é 5%, ela parou com `ORA-20003`.

A tabela final e o histórico não foram afetados; apenas as `trf_*` ficaram incompletas até o arquivo ser restaurado e o pipeline reexecutado (resultado: 0 novos, 0 alterados, 0 removidos).

## Melhorias aplicadas no `python/pipeline.py`

1. Checar arquivos esperados: o passo 1 confere se todos os anos estão presentes e para se faltar algum. Testado com 2025 renomeado: parou no passo 1, antes de solicitar a senha.
2. Comparar volume: o passo 3 compara o total da staging com a última transformação bem-sucedida na `ctl_execucoes`. Testado com o volume normal.
3. Um comando só: os passos rodam em sequência e o próximo só inicia se o anterior terminar com sucesso. Testado.
