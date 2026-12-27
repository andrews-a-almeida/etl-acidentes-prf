# Primeira atualização real da PRF

O pipeline do Azure Data Factory baixou uma nova versão do `datatran2026.csv`, publicada pela PRF depois do download manual inicial. O arquivo passou pelo pipeline do Oracle sem intervenção: as travas deixaram seguir, a reconciliação fechou e o histórico registrou cada mudança.

## O que mudou no arquivo

* `datatran2026.csv`: passou de 17,00 MiB (até 31/10/2026) para 18,72 MiB (já com novembro).
* `datatran2024.csv` e `datatran2025.csv`: mantiveram o mesmo tamanho.

## Resultado do pipeline no Oracle

* Staging: de 206.943 para 213.120 linhas.
* Tratados: de 206.941 para 213.118 linhas.
* Rejeitados: manteve em 2 (os mesmos ids em notação científica).
* Avisos: de 10.890 para 11.213.

Na atualização da tabela final entraram 6.410 novos, 7 alterados e 233 removidos. A conta fecha certinho: 206.941 ativos + 6.410 novos − 233 removidos = 213.118 tratados, confirmado pela reconciliação.

O mesmo arquivo também passou pelo Job do Databricks, e a Gold deu os mesmos números: 6.410 novos, 7 alterados e 233 removidos, partindo dos mesmos 206.941 ativos. As duas versões do pipeline, uma em PL/SQL e outra em PySpark, chegaram ao mesmo resultado numa atualização real.

## Novos e removidos por mês

* 2026-01: 34 removidos, 35 novos
* 2026-02: 32 removidos, 33 novos
* 2026-03: 1 removido, 1 novo
* 2026-04: 1 removido, 2 novos
* 2026-05: 6 removidos, 9 novos
* 2026-06: 4 removidos, 6 novos
* 2026-07: 9 removidos, 13 novos
* 2026-08: 17 removidos, 19 novos
* 2026-09: 28 removidos, 32 novos
* 2026-10: 101 removidos, 142 novos
* 2026-11: 0 removidos, 6.118 novos

Todos os removidos vieram do arquivo de 2026.

## Investigação: troca de ids pela PRF

De janeiro a outubro, para quase todo registro removido apareceu um novo no mesmo mês. A hipótese foi que a PRF trocou o id de alguns acidentes (sai com o antigo e volta com outro).

Para confirmar, os removidos foram cruzados com os novos usando data, hora, BR, km e município:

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

219 dos 233 removidos (94%) têm um par novo com esses cinco campos iguais, confirmando a troca de id. Os outros 14 podem ter sido apagados ou ter mudado de id e de algum desses campos ao mesmo tempo.

Entre os 292 novos de janeiro a outubro, 219 são esses pares. Os 73 restantes provavelmente são registros lançados com atraso.

## Os 7 alterados

As diferenças foram levantadas comparando o histórico com a versão atual, usando `DECODE` (porque ele trata dois `NULL` como iguais, ao contrário do `<>`):

* `773385`: regional
* `807621`: causa e tipo
* `808996`: km e tipo de pista
* `809008`: causa e tipo
* `809306`: causa
* `809455`: latitude e longitude
* `809583`: causa, pessoas, mortos (de 2 para 1) e veículos

Seis dos sete são acidentes com morte. Uma hipótese é que esses casos sejam revisados após investigação, mas os dados sozinhos não confirmam.

## O que isso mostrou

* A automação funcionou: o arquivo novo chegou pelo ADF sem precisar baixar à mão.
* As travas estão bem calibradas: 233 removidos ficam abaixo de 5% dos ativos, então a carga seguiu. Se um arquivo inteiro faltasse, teria parado.
* O histórico foi útil na investigação: sem as versões antigas salvas, não daria para saber o que mudou.
* O id não é estável: um acidente com id trocado entra como removido + novo em vez de alterado. Qualquer contagem sem filtrar `situacao = 'ATIVO'` contaria esses 219 em dobro. Uma melhoria futura é identificar esses pares no próprio pipeline e ligar o id antigo ao novo.
