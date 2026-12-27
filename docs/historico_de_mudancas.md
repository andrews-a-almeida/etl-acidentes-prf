# Histórico de mudanças

A PRF atualiza os arquivos todo mês e, às vezes, corrige anos anteriores. Por isso, a tabela final não é apagada a cada carga: os registros alterados são atualizados e as versões antigas ficam salvas no histórico.

## As tabelas

* `acidentes`: versão mais atual de cada acidente. É a tabela usada nas análises.
* `acidentes_historico`: versão antiga de qualquer acidente que mudou ou sumiu.

Na `acidentes`, a coluna `situacao` indica se o acidente ainda está no arquivo novo (`ATIVO`) ou se saiu (`REMOVIDO`). Nada é apagado de verdade.

## Como uma mudança é detectada

Cada acidente recebe um hash (um código gerado a partir de todos os dados da linha). Se qualquer campo mudar, o hash muda. Assim, basta comparar um único código em vez de checar 30 colunas.

## O que a `prc_atualizar_acidentes` faz

1. Se a `trf_acidentes` estiver vazia, o processo para com erro.
2. Se o hash mudou, a versão antiga vai para o histórico.
3. Se o acidente sumiu do arquivo novo, ele vai para o histórico e recebe `REMOVIDO`. Se mais de 5% dos acidentes sumirem de uma vez, o processo para com erro (provável falha na carga de algum arquivo).
4. O `MERGE` insere os novos registros, atualiza os alterados e reativa os que tinham sido removidos e voltaram.

## Testes

* Primeira carga (tabela vazia): esperado 206.941 novos. Resultado: 206.941 novos.
* Segunda carga (sem mudanças): esperado 0 novos, 0 alterados, 0 removidos. Resultado: igual.
* Simulação (1 acidente com mortos de 1 para 2, 1 apagado, 1 novo): esperado 1 novo, 1 alterado, 1 removido. Resultado: igual. O histórico guardou a versão com 1 morto e o apagado ficou como `REMOVIDO`.

Após os testes, as tabelas finais foram zeradas e recarregadas com os dados reais.
