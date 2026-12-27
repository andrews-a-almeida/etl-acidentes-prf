# Primeira atualização real da PRF

O pipeline do Azure Data Factory baixou uma versão nova do `datatran2026.csv`, publicada pela PRF depois do download feito à mão. Esse arquivo passou pelo pipeline do Oracle sem nenhuma intervenção: as travas deixaram passar, a reconciliação fechou e o histórico guardou cada mudança.

## O que mudou no arquivo

| Arquivo | Versão antiga | Versão nova |
| --- | --- | --- |
| `datatran2026.csv` | 17,00 MiB, até 31/10/2026 | 18,72 MiB, com novembro |
| `datatran2024.csv` e `datatran2025.csv` | Mesmo tamanho | Mesmo tamanho |

## Resultado do pipeline do Oracle

| Etapa | Antes | Depois |
| --- | --- | --- |
| Linhas na staging | 206.943 | 213.120 |
| Tratados | 206.941 | 213.118 |
| Rejeitados | 2 | 2 (os mesmos ids em notação científica) |
| Avisos | 10.890 | 11.213 |

Atualização da tabela final: **6.410 novos, 7 alterados e 233 removidos.**

Conta: 206.941 ativos + 6.410 novos − 233 removidos = 213.118, igual aos tratados. A reconciliação confirmou.

## Os novos e os removidos por mês

| Mês | Removidos | Novos |
| --- | --- | --- |
| 2026-01 | 34 | 35 |
| 2026-02 | 32 | 33 |
| 2026-03 | 1 | 1 |
| 2026-04 | 1 | 2 |
| 2026-05 | 6 | 9 |
| 2026-06 | 4 | 6 |
| 2026-07 | 9 | 13 |
| 2026-08 | 17 | 19 |
| 2026-09 | 28 | 32 |
| 2026-10 | 101 | 142 |
| 2026-11 | 0 | 6.118 |

Todos os removidos são do arquivo de 2026.

## Investigação: a PRF trocou ids

Em todo mês de janeiro a outubro, para cada removido apareceu quase sempre um novo. A hipótese foi que a PRF trocou o id de alguns acidentes: o acidente sai com o id antigo e volta com outro.

Para conferir, cada removido foi comparado com os novos pela mesma data, hora, BR, km e município:

```sql
SELECT COUNT(DISTINCT r.id_acidente) AS removidos_com_par
FROM   acidentes r
JOIN   acidentes n
  ON   n.data_acidente = r.data_acidente
 AND   n.hora_acidente = r.hora_acidente
 AND   n.br            = r.br
 AND   n.km            = r.km
 AND   n.municipio     = r.municipio
WHERE  r.situacao = 'REMOVIDO'
  AND  n.situacao = 'ATIVO'
  AND  n.dt_inclusao >= TRUNC(SYSDATE);
```

**219 dos 233 removidos (94%) têm um par novo**, com a mesma data, hora, BR, km e município. A troca de id está confirmada para esses 219. Os outros 14 podem ter sido apagados pela PRF, ou podem ter mudado de id e também de algum desses cinco campos.

Dos 292 novos de janeiro a outubro, 219 são esses pares. Os outros 73 são, provavelmente, acidentes registrados com atraso.

## Os 7 alterados

As colunas que mudaram foram encontradas comparando a versão antiga (no histórico) com a atual. O `DECODE` foi usado porque ele trata dois `NULL` como iguais, e o `<>` não.

| Acidente | O que a PRF corrigiu |
| --- | --- |
| 773385 | regional |
| 807621 | causa e tipo |
| 808996 | km e tipo de pista |
| 809008 | causa e tipo |
| 809306 | causa |
| 809455 | latitude e longitude |
| 809583 | causa, pessoas, mortos (de 2 para 1) e veículos |

Seis dos sete são acidentes com morte. Uma hipótese é que a PRF revise esses casos depois da investigação, mas os dados sozinhos não confirmam isso.

## O que isso mostra sobre o projeto

- **A automação pegou a mudança sozinha.** O arquivo novo chegou pelo ADF, sem download à mão.
- **As travas foram calibradas certo.** 233 removidos é menos de 5% dos ativos, e a atualização seguiu. Se um arquivo inteiro tivesse sumido, ela teria parado.
- **O histórico serviu para investigar.** Sem as versões antigas guardadas, não daria para descobrir o que a PRF corrigiu.
- **Limite encontrado: o id não é estável.** Um acidente com id trocado aparece como removido + novo, e não como alterado. Contar acidentes sem filtrar `situacao = 'ATIVO'` contaria esses 219 em dobro. Uma melhoria futura seria detectar esses pares no próprio pipeline e ligar o id antigo ao novo.
