from pathlib import Path

# Pastas do projeto, calculadas a partir do lugar deste arquivo
PASTA_PROJETO = Path(__file__).resolve().parent.parent
PASTA_DADOS = PASTA_PROJETO / "data" / "raw"
PASTA_LOGS = PASTA_PROJETO / "logs"
MODELO_CTL = PASTA_PROJETO / "sql" / "01_staging" / "carga_stg_acidentes.ctl.template"


def gerar_ctl(nome_base):
    """Cria o arquivo de controle de um CSV, a partir do modelo."""
    modelo = MODELO_CTL.read_text(encoding="utf-8")
    conteudo = modelo.replace("{arquivo}", nome_base)
    caminho_ctl = PASTA_LOGS / f"carga_{nome_base}.ctl"
    caminho_ctl.write_text(conteudo, encoding="utf-8")
    return caminho_ctl


if __name__ == "__main__":
    for csv in sorted(PASTA_DADOS.glob("datatran*.csv")):
        nome_base = csv.stem
        ctl = gerar_ctl(nome_base)
        print(f"{csv.name} -> {ctl.relative_to(PASTA_PROJETO)}")
