"""
pipeline.py
Roda o pipeline inteiro com um comando:  python python\\pipeline.py

Cada passo só roda se o anterior deu certo. Se algum falhar, o pipeline
para e mostra o motivo.
  1. Confere se os arquivos esperados existem
  2. Carga da staging (registrada no ctl_execucoes)
  3. Confere se o volume não caiu demais em relação à última execução
  4. Transformação  (prc_transformar_acidentes)
  5. Atualização    (prc_atualizar_acidentes)
  6. Reconciliação: staging = tratados + rejeitados, e ativos = tratados
"""
import getpass
import sys
from pathlib import Path

import oracledb

# Reaproveita as funções da carga (é para isso que serve o
# "if __name__ == '__main__'" do carga_staging.py)
from carga_staging import (
    DSN,
    PASTA_DADOS,
    RESULTADOS_SQLLDR,
    USUARIO,
    contar_por_arquivo,
    esvaziar_staging,
    gerar_ctl,
    rodar_sqlldr,
)

ARQUIVOS_ESPERADOS = ["datatran2024.csv", "datatran2025.csv", "datatran2026.csv"]
QUEDA_MAXIMA = 0.05   # 5%: mesma tolerância da trava da atualização


class FalhaPipeline(Exception):
    """Erro de um passo do pipeline (o motivo vai na mensagem)."""


# ---------------------------------------------------------------------
# Passo 1: arquivos
# ---------------------------------------------------------------------
def checar_arquivos():
    faltando = [nome for nome in ARQUIVOS_ESPERADOS if not (PASTA_DADOS / nome).exists()]
    if faltando:
        raise FalhaPipeline("Arquivos não encontrados em data/raw: " + ", ".join(faltando))
    print("  Os", len(ARQUIVOS_ESPERADOS), "arquivos esperados existem.")


# ---------------------------------------------------------------------
# Passo 2: carga (com registro no ctl_execucoes)
# ---------------------------------------------------------------------
def carregar_staging(conexao, senha):
    with conexao.cursor() as cursor:
        id_execucao = cursor.var(int)
        cursor.callproc("prc_log_inicio", ["CARGA", id_execucao])

        try:
            esvaziar_staging(conexao)
            for nome in ARQUIVOS_ESPERADOS:
                nome_base = Path(nome).stem
                ctl = gerar_ctl(nome_base)
                resultado = rodar_sqlldr(nome_base, ctl, senha)
                status = RESULTADOS_SQLLDR.get(resultado.returncode, f"código {resultado.returncode}")
                print(f"  {nome}: {status}")
                if resultado.returncode not in (0, 2):
                    raise FalhaPipeline(f"SQL*Loader falhou em {nome}:\n{resultado.stdout}")

            total = sum(qtd for _, qtd in contar_por_arquivo(conexao))
            print("  Total na staging:", total)

            cursor.callproc("prc_log_fim", [id_execucao.getvalue(), "SUCESSO"],
                            {"p_qtd_entrada": total,
                             "p_resumo": "arquivos=" + str(len(ARQUIVOS_ESPERADOS))})
            return total

        except Exception as erro:
            cursor.callproc("prc_log_fim", [id_execucao.getvalue(), "ERRO"],
                            {"p_mensagem_erro": str(erro)})
            raise


# ---------------------------------------------------------------------
# Passo 3: volume
# ---------------------------------------------------------------------
def checar_volume(conexao, total_staging):
    with conexao.cursor() as cursor:
        cursor.execute("""
            SELECT qtd_entrada
            FROM   ctl_execucoes
            WHERE  etapa = 'TRANSFORMACAO' AND status = 'SUCESSO'
            ORDER  BY id_execucao DESC
            FETCH  FIRST 1 ROWS ONLY
        """)
        linha = cursor.fetchone()

    if linha is None:
        print("  Primeira execução: não há volume anterior para comparar.")
        return

    anterior = linha[0]
    minimo = anterior * (1 - QUEDA_MAXIMA)
    print(f"  Anterior: {anterior}  |  Agora: {total_staging}  |  Mínimo aceito: {minimo:.0f}")
    if total_staging < minimo:
        raise FalhaPipeline(
            f"O volume caiu de {anterior} para {total_staging} linhas (mais de 5%). "
            "Verifique os arquivos antes de seguir.")


# ---------------------------------------------------------------------
# Passos 4 e 5: procedures (mostra o resumo do DBMS_OUTPUT)
# ---------------------------------------------------------------------
def rodar_procedure(conexao, nome):
    with conexao.cursor() as cursor:
        cursor.callproc("dbms_output.enable")
        cursor.callproc(nome)

        linha = cursor.var(str)
        status = cursor.var(int)
        while True:
            cursor.callproc("dbms_output.get_line", [linha, status])
            if status.getvalue() != 0:
                break
            print("  " + linha.getvalue())


# ---------------------------------------------------------------------
# Passo 6: reconciliação
# ---------------------------------------------------------------------
def contar(conexao, sql):
    with conexao.cursor() as cursor:
        cursor.execute(sql)
        return cursor.fetchone()[0]


def reconciliar(conexao):
    staging = contar(conexao, "SELECT COUNT(*) FROM stg_acidentes")
    tratados = contar(conexao, "SELECT COUNT(*) FROM trf_acidentes")
    rejeitados = contar(conexao, "SELECT COUNT(*) FROM trf_rejeitados")
    ativos = contar(conexao, "SELECT COUNT(*) FROM acidentes WHERE situacao = 'ATIVO'")

    checagens = [
        ("staging = tratados + rejeitados", staging, tratados + rejeitados),
        ("ativos na tabela final = tratados", ativos, tratados),
    ]
    falhou = False
    for descricao, esquerda, direita in checagens:
        ok = esquerda == direita
        falhou = falhou or not ok
        print(f"  {'OK    ' if ok else 'FALHOU'} {descricao}: {esquerda} = {direita}")

    if falhou:
        raise FalhaPipeline("A reconciliação não bateu. Veja as linhas acima.")


# ---------------------------------------------------------------------
# Execução
# ---------------------------------------------------------------------
if __name__ == "__main__":
    try:
        print("1. Arquivos")
        checar_arquivos()

        senha = getpass.getpass("Senha do PRF: ")
        with oracledb.connect(user=USUARIO, password=senha, dsn=DSN) as conexao:
            print("2. Carga da staging")
            total = carregar_staging(conexao, senha)

            print("3. Volume")
            checar_volume(conexao, total)

            print("4. Transformação")
            rodar_procedure(conexao, "prc_transformar_acidentes")

            print("5. Atualização")
            rodar_procedure(conexao, "prc_atualizar_acidentes")

            print("6. Reconciliação")
            reconciliar(conexao)

        print("\nPipeline concluído com sucesso.")

    except (FalhaPipeline, oracledb.DatabaseError) as erro:
        print(f"\nPIPELINE INTERROMPIDO: {erro}")
        sys.exit(1)
