# H-05 · Delegação sem restrições — WS01

| | |
| --- | --- |
| **Vulnerabilidade** | VULN-005 |
| **Passo de ataque** | [`attack/AT-06-delegacao-dcsync.md`](../attack/AT-06-delegacao-dcsync.md) |
| **Técnica ATT&CK** | T1187 Forced Authentication · T1558 · T1003.006 DCSync |
| **Gravidade antes** | CVSS 3.1 = **8.0 (Alta)** — `AV:N/AC:H/PR:H/UI:N/S:C/C:H/I:H/A:H` |
| **Gravidade depois** | este vetor: CVSS 3.1 **0.0** (marca removida) · risco residual **Baixo** (defesa em profundidade por aplicar) |
| **Estado** | Provada (re-teste ao vivo, 2026-12-04) |

## O que mudou

O computador WS01 (uma estação) estava marcado como **"de confiança para delegação" (unconstrained)** — algo que só os controladores de domínio deviam ter. Com essa marca, quando o `DC01$` se autenticava na WS01, a WS01 guardava o **TGT** do DC, que permitia replicar o domínio (DCSync da `krbtgt`). A correção **remove a marca**.

Na role `misconfigurations` ([bloco VULN-005](../lab/ansible/roles/misconfigurations/tasks/main.yml)), com `ribeira_weak_vuln_005: false`: `Set-ADComputer WS01 -TrustedForDelegation $false`. No AD vê-se no `userAccountControl`: o bit `TRUSTED_FOR_DELEGATION` (`0x80000`) deixa de estar ligado. Aplicação: `ansible-playbook site.yml --tags vuln_005 --limit DC01`.

## Re-teste

| | Antes (VULN-005 ativa) | Depois (corrigida) |
| --- | --- | --- |
| `TrustedForDelegation` do WS01 | `True` (`UAC` com `TRUSTED_FOR_DELEGATION`) | `False` (sem o bit) |
| `impacket-findDelegation` | lista `WS01$` + `DC01$` como Unconstrained | só `DC01$` (normal); **`WS01$` desaparece** |

A enumeração que o atacante faz no passo 1 do AT-06 deixa de encontrar o WS01 como alvo. O `DC01$` continua a aparecer — e **é suposto**: os controladores de domínio são, por desenho, de confiança para delegação.

**Porque não repeti a coação completa:** todo o AT-06 (Rubeus como SYSTEM, coação do DC, captura do TGT) depende da WS01 ter a marca de delegação. Removida a **pré-condição**, o DC já não entrega um TGT reutilizável à WS01 — não há bilhete para capturar. Repetir a coação obrigaria a voltar a desligar a firewall e o Defender da WS01 (alterações de laboratório já revertidas) para demonstrar um resultado que a remoção da marca já garante. A prova de configuração + a enumeração do atacante são suficientes e mais limpas.

Evidência em [`hardening/evidence/H-05/`](evidence/H-05/):

| Ficheiro | O que mostra |
| --- | --- |
| `01-antes-delegacao.png` | `TrustedForDelegation=True`, UAC com a marca |
| `02-corrigir-playbook.png` | playbook: `VULN-005 — CORRIGIDA (sem delegação)` |
| `03-depois-delegacao.png` | `TrustedForDelegation=False`, UAC sem a marca |
| `04-findDelegation-so-dc.png` | `findDelegation` só mostra `DC01$`; `WS01$` desapareceu |

## Deteção

A regra `delegacao_sem_restricoes.yml` dispara com o evento **4624** de um `DC01$` numa estação (um DC a autenticar-se num posto é anómalo) e/ou a replicação pedida fora do padrão. Removida a delegação, o DC já não se autentica na WS01 desta forma, por isso o padrão deixa de poder acontecer de modo legítimo. A regra continua a valer como rede de segurança.

## Risco que fica

A correção remove a marca no WS01, mas a defesa completa contra delegação (prevista no registo) vai mais longe:

- **Proteger as contas privilegiadas:** pôr os DCs e as contas de administração no grupo **Protected Users** e marcar contas sensíveis como *"a conta é sensível e não pode ser delegada"* — assim, mesmo que exista delegação algures, os bilhetes dessas contas não são delegáveis.
- **Modelo de camadas (tiering)** e **LAPS**, e **não pôr grupos de TI como administradores locais dos postos** (foi esse elo — `Admins-TI` admin local da WS01 — que ligou o AT-03 ao AT-06). Esta última já está anotada para o hardening (`ribeira_ws01_it_local_admin`).
- **Preferir delegação restrita (constrained/RBCD)** quando a delegação for mesmo necessária, nunca unconstrained.

## Comandos

> Os comandos `ansible` correm no **Mac**, a partir de `lab/ansible/` e com o `.venv`; o `impacket-*` corre no **Kali**.

```bash
# Verificar a delegação do WS01 (no Mac, via Ansible como Administrator)
ansible DC01 -i inventory.yml -m ansible.windows.win_shell -a '$c=Get-ADComputer WS01 -Properties TrustedForDelegation; "TrustedForDelegation=$($c.TrustedForDelegation)"'

# Corrigir
ansible-playbook -i inventory.yml site.yml --tags vuln_005 --limit DC01

# Re-testar (no Kali, a enumeração do atacante, com bilhete Kerberos)
impacket-getTGT ribeira.test/ana.teste
export KRB5CCNAME=$HOME/ana.teste.ccache
impacket-findDelegation ribeira.test/ana.teste -k -no-pass -dc-ip 192.168.64.10
# antes: WS01$ + DC01$ Unconstrained | depois: só DC01$ (normal)
```
