# Ribeira Purple Lab

[![detections](https://github.com/lucasbaccoistec/ribeira-purple-lab/actions/workflows/detections.yml/badge.svg)](https://github.com/lucasbaccoistec/ribeira-purple-lab/actions/workflows/detections.yml)

Laboratório de Active Directory **como código** para praticar o ciclo completo de um teste de intrusão: **Atacar, Detetar, Corrigir, Provar**. Corre num único Mac com Apple Silicon e usa só ferramentas gratuitas.

> **Estado: projeto completo.** O ciclo **Atacar → Detetar → Corrigir → Provar** está fechado nas 5 vulnerabilidades: cadeia de ataque documentada (AT-01 a AT-06), 4 regras de deteção testadas automaticamente em CI, 5 correções provadas (antes e depois) e um relatório de nível cliente em PDF. O `make check` passa e os GitHub Actions correm verdes.

## A ideia numa frase

Monto uma empresa fictícia do Porto, a **Ribeira**, dentro do meu Mac. Ataco-a como um atacante que já entrou numa estação de trabalho, escrevo as regras que apanham cada passo, corrijo as falhas e provo, repetindo o ataque, que a correção funciona.

## Resultado

- A partir da conta de **uma funcionária sem privilégios**, o domínio cai por **dois caminhos independentes** — um deles num **único passo** (um modelo de certificado mal configurado que deixa forjar a identidade de administrador).
- As **5 vulnerabilidades** foram atacadas, detetadas (4 por regra Sigma testada em CI; a 5.ª é um ponto cego de rede, assumido e documentado), corrigidas e **provadas** repetindo o ataque — incluindo um caso em que o re-teste comportamental revelou que a primeira correção estava incompleta.
- Tudo **como código** e reproduzível: o Ansible monta o laboratório do zero, os testes de deteção correm sozinhos (CI), e cada passo tem evidência do antes e do depois.

## Demonstração

Vídeo de ~3 minutos com a cadeia completa, do acesso inicial ao controlo do domínio, e a prova de que as correções funcionam: *(link a adicionar)*

## Entregáveis

- [x] **Laboratório como código** (`lab/`): três máquinas virtuais configuradas por Ansible, com as falhas propositadas registadas em [`docs/vulnerability-register.md`](docs/vulnerability-register.md).
- [x] **Cadeia de ataque documentada** (`attack/`): do acesso inicial como utilizador sem privilégios até administrador do domínio, com a técnica MITRE ATT&CK, a evidência e a explicação de cada passo.
- [x] **Deteção como código** (`detections/`): regras Sigma escritas por mim, testadas automaticamente contra eventos reais exportados do laboratório (GitHub Actions) e um mapa de cobertura no ATT&CK Navigator. São 4 regras (VULN-001, 002, 003 e 005); a VULN-004 (LLMNR/NTLMv1) é um ponto cego documentado em [`detections/README.md`](detections/README.md), não uma regra em falta.
- [x] **Correção e prova** (`hardening/`): uma correção por falha e a repetição do ataque a mostrar o antes e o depois.
- [x] **Relatório de nível cliente** (`report/`): [`relatorio.md`](report/relatorio.md) — resumo executivo, diagrama da cadeia, os 5 achados com CVSS, evidência, remediação e re-teste. Gera-se em PDF com `make report`.

## Arquitetura

```mermaid
flowchart LR
    subgraph MAC["Mac M4 com UTM (Shared Network 192.168.64.0/24)"]
        KALI["KALI<br/>Kali Linux ARM64<br/>atacante"]
        WS01["WS01<br/>Windows 11 Pro ARM64<br/>estação de trabalho"]
        DC01["DC01<br/>Windows Server 2022 x64 (emulado)<br/>AD DS, DNS, AD CS"]
    end
    KALI -- "acesso inicial" --> WS01
    KALI -- "ataques ao domínio" --> DC01
    WS01 -- "DNS e início de sessão" --> DC01
    DC01 -. "eventos" .-> EVTX[("EVTX exportados")]
    WS01 -. "eventos" .-> EVTX
    EVTX --> CHAINSAW["Chainsaw + regras Sigma<br/>(no Mac e no GitHub Actions)"]
```

Detalhes, endereços e recursos de cada máquina em [`docs/architecture.md`](docs/architecture.md). A história da empresa e as regras do jogo estão em [`docs/scenario.md`](docs/scenario.md).

## Ferramentas (todas gratuitas)

| Função | Ferramenta |
| --- | --- |
| Virtualização | UTM |
| Controlador de domínio | Windows Server 2022, edição de avaliação (180 dias), emulado em x86_64 |
| Estação de trabalho | Windows 11 Pro ARM64 (ISO oficial da Microsoft) |
| Atacante | Kali Linux ARM64 (Impacket, NetExec, Certipy, BloodHound Community Edition) |
| Automação do laboratório | Ansible, a partir do Mac |
| Deteção | Registo de Segurança do Windows, regras Sigma, Chainsaw, ATT&CK Navigator (Sysmon é opcional e não foi usado nestas regras) |
| Testes automáticos | GitHub Actions |
| Relatório | Markdown, convertido para PDF com Pandoc e Typst |

## Requisitos

- Mac com Apple Silicon e 16 GB de RAM (as três máquinas ligadas gastam cerca de 10 GB).
- Cerca de 120 GB livres em disco.
- Python 3.11 ou mais recente (no Mac: `brew install python@3.13`), Git e Make (`xcode-select --install`).
- Para gerar o PDF do relatório: `brew install pandoc typst`.

## Como reproduzir

```bash
make setup    # cria o ambiente Python (.venv) e instala o Ansible e as ferramentas de teste
make check    # valida o YAML, o playbook e as regras Sigma, e corre os testes de deteção
make help     # lista todos os comandos
```

Se o `python3` do teu Mac for antigo: `make setup PYTHON=python3.13`. A montagem das máquinas, passo a passo, está em [`lab/README.md`](lab/README.md).

## Estrutura

```text
docs/         arquitetura, cenário, registo de vulnerabilidades, registo da semana 0
lab/          Ansible (lab/ansible) e scripts PowerShell (lab/scripts)
attack/       cadeia de ataque, um ficheiro por passo (modelo em attack/_template.md)
detections/   regras Sigma, amostras de eventos e testes automáticos
hardening/    correções e re-testes
report/       relatório (relatorio.md), modelo e PDF gerado (make report)
```

## Plano e execução (4 semanas, ~36 horas por semana)

Versão completa: 5 falhas propositadas e uma cadeia de ataque de 6 passos. São cerca de 144 horas, 18 delas de folga. **Foi executada na íntegra — sem recorrer aos cortes previstos mais abaixo.**

| Semana | Horas | Foco | No fim tem de existir |
| --- | --- | --- | --- |
| 1 | 33 + 3 de folga | Teste de viabilidade nos dois primeiros dias (semana 0) e depois o laboratório como código com Ansible | O plano A, B ou C decidido em [`docs/week-0-log.md`](docs/week-0-log.md). O Ansible monta o domínio do zero, com as 5 falhas registadas e aplicadas |
| 2 | 33 + 3 de folga | Cadeia de ataque documentada, 6 passos | `attack/AT-01` a `AT-06`, cada um com comandos, evidência e técnica ATT&CK, e os eventos exportados |
| 3 | 30 + 6 de folga | Deteção como código e testes automáticos; começam as correções | 5 a 6 regras Sigma com casos de teste, `make check` a passar e uma ficha de correção por falha |
| 4 | 30 + 6 de folga | Correção e prova, relatório, vídeo de 3 minutos e README final | O ataque falha depois da correção. Relatório em PDF, vídeo e README prontos |

**Pontos de controlo:** no fim de cada semana confirmei a última coluna da tabela; se algo falhasse, o plano previa aplicar logo o corte seguinte, sem esperar pela semana seguinte.

**Cortes previstos como contingência** (por esta ordem; não foram precisos):

1. Sai o AD CS (bónus) e o que depende dele: ficam 5 passos e 4 falhas.
2. Versão núcleo: 4 passos e 3 falhas.
3. Versão mínima: 3 passos e 2 falhas.

No quarto dia da semana 4 o âmbito congelava: a partir daí, só provar e escrever. O plano foi ajustado ao resultado do teste de viabilidade (ver [`docs/week-0-log.md`](docs/week-0-log.md)).

## Aviso legal

Tudo o que está neste repositório foi feito e testado num laboratório próprio, isolado e sem ligação a sistemas de terceiros. Em Portugal, o acesso ilegítimo a sistemas informáticos é crime (artigo 6.º da Lei do Cibercrime, Lei n.º 109/2009). Usa estas técnicas apenas no teu laboratório ou em alvos com autorização escrita e âmbito explícito.

## Licença

Código e documentação sob licença MIT (ver [`LICENSE`](LICENSE)). Os ISOs e as ferramentas de terceiros não estão incluídos nem são redistribuídos: cada um tem a sua licença. O Chainsaw (GPL-3.0) é descarregado só na altura de correr os testes.
