# Relatório de incidentes (falhas simuladas)

Para testar as proteções do pipeline, duas falhas comuns foram simuladas de propósito. Os registros estão na tabela `ctl_execucoes`.

## Incidente 1: a carga falhou e a staging ficou vazia

**O que aconteceu:** a staging foi esvaziada (`TRUNCATE`) e nada foi carregado depois. Isso já tinha acontecido de verdade durante o desenvolvimento, quando o script de carga falhou por um problema de codificação de texto.

**Como foi detectado:** a transformação verifica, antes de tudo, se a staging tem linhas. Ela parou com o erro `ORA-20001: Staging vazia`, e o erro ficou registrado no `ctl_execucoes`.

**Impacto:** nenhum. A verificação fica antes de apagar as tabelas tratadas, então elas continuaram com os 206.941 acidentes.

## Incidente 2: um arquivo não foi carregado

**O que aconteceu:** o arquivo de 2025 foi renomeado, e a carga carregou só 2024 e 2026 (134.414 linhas em vez de 206.943).

**Como foi detectado:** a carga e a transformação terminaram com sucesso, porque não sabem quantos arquivos deveriam existir. Quem detectou foi a atualização da tabela final: 72.529 acidentes (35%) "sumiriam" de uma vez. Ela parou com o erro `ORA-20003`, porque o limite é 5%.

**Impacto:** nenhum na tabela final nem no histórico. Mas as tabelas `trf_*` ficaram com dados incompletos até a carga ser refeita.

**Como foi resolvido:** o arquivo voltou ao nome original, e a carga, a transformação e a atualização foram rodadas de novo. Resultado: 0 novos, 0 alterados, 0 removidos.

## Melhorias propostas

1. **A carga deve saber quais arquivos esperar.** Hoje ela carrega o que encontrar. Ela deveria conferir se existe um arquivo para cada ano esperado e parar se faltar algum.
2. **Comparar o volume com a execução anterior.** No `ctl_execucoes`, a transformação recebeu 206.943 linhas numa execução e 134.414 na seguinte. Uma queda grande de uma execução para outra deveria gerar um alerta antes de seguir.
3. **Rodar as etapas em sequência, por um único comando**, que só passa para a próxima etapa se a anterior deu certo. Hoje cada etapa é rodada separadamente.

## Situação das melhorias

As três melhorias foram implementadas no `python/pipeline.py`:

| Melhoria | Como ficou | Testado |
|---|---|---|
| 1. Saber quais arquivos esperar | O passo 1 confere a lista de arquivos esperados e para se faltar algum | Com o arquivo de 2025 renomeado, o pipeline parou no passo 1, antes de pedir a senha |
| 2. Comparar o volume | O passo 3 compara o total da staging com a última transformação de sucesso do `ctl_execucoes` | Sim, com o volume normal |
| 3. Um comando só | Os passos rodam em sequência e cada um só começa se o anterior deu certo | Sim |
