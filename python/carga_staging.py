import getpass                      # NOVO
import subprocess                   # NOVO
from pathlib import Path

import oracledb                     # NOVO

# Pastas do projeto, calculadas a partir do lugar deste arquivo
PASTA_PROJETO = Path(__file__).resolve().parent.parent
PASTA_DADOS = PASTA_PROJETO / "data" / "raw"
PASTA_REJEITADOS = PASTA_PROJETO / "data" / "rejected"     # NOVO
PASTA_LOGS = PASTA_PROJETO / "logs"
MODELO_CTL = PASTA_PROJETO / "sql" / "01_staging" / "carga_stg_acidentes.ctl.template"

# Conexão com o banco                                       # NOVO
USUARIO = "prf"
DSN = "localhost:1521/FREEPDB1"

# Significado dos códigos de saída do sqlldr                # NOVO
RESULTADOS_SQLLDR = {
    0: "OK",
    1: "FALHOU",
    2: "OK COM AVISOS (veja o log)",
    3: "ERRO GRAVE",
    4: "ERRO GRAVE",
}


def gerar_ctl(nome_base):
    """Cria o arquivo de controle de um CSV, a partir do modelo."""
    modelo = MODELO_CTL.read_text(encoding="utf-8")
    conteudo = modelo.replace("{arquivo}", nome_base)
    caminho_ctl = PASTA_LOGS / f"carga_{nome_base}.ctl"
    caminho_ctl.write_text(conteudo, encoding="utf-8")
    return caminho_ctl


def esvaziar_staging(conexao):                              # NOVO
    """Apaga todas as linhas da staging (staging temporária)."""
    with conexao.cursor() as cursor:
        cursor.execute("TRUNCATE TABLE stg_acidentes")


def rodar_sqlldr(nome_base, ctl, senha):
    """Roda o SQL*Loader para um arquivo e devolve o resultado."""
    log = PASTA_LOGS / f"carga_{nome_base}.log"
    arquivo_bad = PASTA_REJEITADOS / f"{nome_base}.bad"
    arquivo_bad.unlink(missing_ok=True)

    comando = [
        "sqlldr",
        f"userid={USUARIO}/{senha}@{DSN}",
        f"control={ctl.relative_to(PASTA_PROJETO)}",        # MUDOU
        f"log={log.relative_to(PASTA_PROJETO)}",            # MUDOU
    ]
    return subprocess.run(
        comando,
        cwd=PASTA_PROJETO,
        capture_output=True,
        text=True,
        encoding="cp1252",                                  # MUDOU
        errors="replace",                                   # MUDOU
    )
def contar_por_arquivo(conexao):                            # NOVO
    """Conta quantas linhas de cada arquivo estão na staging."""
    with conexao.cursor() as cursor:
        cursor.execute("""
            SELECT arquivo_origem, COUNT(*)
            FROM stg_acidentes
            GROUP BY arquivo_origem
            ORDER BY arquivo_origem
        """)
        return cursor.fetchall()


if __name__ == "__main__":
    senha = getpass.getpass("Senha do PRF: ")

    with oracledb.connect(user=USUARIO, password=senha, dsn=DSN) as conexao:
        esvaziar_staging(conexao)
        print("Staging esvaziada.")

        for csv in sorted(PASTA_DADOS.glob("datatran*.csv")):
            nome_base = csv.stem
            ctl = gerar_ctl(nome_base)
            resultado = rodar_sqlldr(nome_base, ctl, senha)
            status = RESULTADOS_SQLLDR.get(resultado.returncode, f"código {resultado.returncode}")
            print(f"{csv.name}: {status}")
            if resultado.returncode not in (0, 2):
                print(resultado.stdout)

        print("\nLinhas na staging por arquivo:")
        for arquivo, total in contar_por_arquivo(conexao):
            print(f"  {arquivo}: {total}")