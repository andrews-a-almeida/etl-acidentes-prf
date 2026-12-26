# Histórico de mudanças

A PRF atualiza os arquivos todo mês e também corrige anos anteriores. Por isso, a tabela final não é apagada a cada execução: ela é atualizada, e o que muda fica guardado.

## As tabelas

| Tabela | O que guarda |
|---|---|
| `acidentes` | A versão mais atual de cada acidente. É a tabela usada nas análises. |
| `acidentes_historico` | A versão antiga de cada acidente que mudou ou sumiu. |

Na `acidentes`, a coluna `situacao` diz se o acidente está no arquivo mais recente (`ATIVO`) ou se sumiu dele (`REMOVIDO`). Um acidente removido não é apagado.

## Como uma mudança é detectada

Cada acidente ganha um **hash**: um código calculado a partir de todos os seus dados. Se qualquer valor mudar, o código muda. Assim, para saber se um acidente foi alterado, basta comparar um código em vez de 30 colunas.

## O que acontece a cada execução (`prc_atualizar_acidentes`)

1. Se a `trf_acidentes` estiver vazia, para com erro.
2. Acidentes com o hash diferente: a versão antiga vai para o histórico.
3. Acidentes que sumiram: vão para o histórico e ficam como `REMOVIDO`.
   Se mais de 5% dos acidentes sumirem de uma vez, a procedure para com erro, porque o mais provável é um problema na carga (por exemplo, um arquivo que não carregou).
4. O `MERGE` insere os acidentes novos e atualiza os que mudaram.

## Testes feitos

| Teste | Resultado esperado | Resultado |
|---|---|---|
| Primeira execução, tabela vazia | 206.941 novos | 206.941 novos |
| Segunda execução, sem mudanças | 0 novos, 0 alterados, 0 removidos | Igual |
| Versão simulada: 1 acidente com mortos de 1 para 2, 1 acidente apagado e 1 acidente novo | 1 novo, 1 alterado, 1 removido | Igual. O histórico guardou a versão com 1 morto e o acidente apagado ficou como `REMOVIDO`. |

Depois do teste, os dados reais foram recarregados e as tabelas finais foram zeradas e carregadas de novo, para não ficar nenhum dado de teste.
