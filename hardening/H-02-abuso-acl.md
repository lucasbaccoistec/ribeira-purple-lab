# H-02 · Abuso de ACL — Suporte-TI sobre a adm.ti

| | |
| --- | --- |
| **Vulnerabilidade** | VULN-002 |
| **Passo de ataque** | [`attack/AT-03-abuso-acl.md`](../attack/AT-03-abuso-acl.md) |
| **Técnica ATT&CK** | T1098 Account Manipulation |
| **Gravidade antes** | CVSS 3.1 = **8.8 (Alta)** — `AV:N/AC:L/PR:L/UI:N/S:U/C:H/I:H/A:H` |
| **Gravidade depois** | este vetor: CVSS 3.1 **0.0** (ACE removido) · risco residual **Baixo** (depende de rever as restantes ACLs do domínio) |
| **Estado** | Provada (re-teste ao vivo, 2026-12-03) |

## O que mudou

O grupo `Suporte-TI` tinha o direito estendido **ForceChangePassword** (repor password sem saber a antiga) sobre a conta de administração `adm.ti`. A correção remove esse ACE da ACL da `adm.ti`.

Na role `misconfigurations` ([tarefa "VULN-002 | Direito de repor..."](../lab/ansible/roles/misconfigurations/tasks/main.yml)), com `ribeira_weak_vuln_002: false`: o bloco de PowerShell procura o ACE (GUID `00299570-246d-11d0-a768-00aa006e0529`, identidade = SID do Suporte-TI) e, se existir, remove-o com `RemoveAccessRule` + `Set-Acl`. Aplicação: `ansible-playbook site.yml --tags vuln_002 --limit DC01`.

O grupo `Suporte-TI` continua a existir e a poder fazer o seu trabalho legítimo (repor passwords de contas de utilizador comuns); perde apenas o poder sobre a conta privilegiada.

## Re-teste

Para isolar esta vulnerabilidade da VULN-001 (já corrigida, que trocou a password da `svc-backup`), devolvi ao atacante um "pé dentro" na `svc-backup` — uma password de teste conhecida, simulando o acesso que ele teria obtido na cadeia real por Kerberoasting. Mostra-se assim que é a **ACL** que protege a conta, e não o acaso de a VULN-001 estar corrigida.

| | Antes (VULN-002 ativa) | Depois (corrigida) |
| --- | --- | --- |
| ACL da `adm.ti` (dsacls) | `Allow RIBEIRA\Suporte-TI → Reset Password` | sem ACE do Suporte-TI (`ACE-REMOVIDO`) |
| `net rpc password` como `svc-backup` | sucesso (sem saída) — conta tomada | **`NT_STATUS_ACCESS_DENIED`** |

Mesmo com a `svc-backup` controlada, a reposição da password da `adm.ti` é recusada.

Evidência em [`hardening/evidence/H-02/`](evidence/H-02/):

| Ficheiro | O que mostra |
| --- | --- |
| `01-antes-acl-suporte-ti.png` | dsacls: `Suporte-TI → Reset Password` presente |
| `02-corrigir-playbook.png` | playbook: `VULN-002 — CORRIGIDA (direito removido)` |
| `03-depois-acl-removido.png` | dsacls: `ACE-REMOVIDO` (sem Suporte-TI) |
| `04-depois-access-denied.png` | `net rpc password` → `Access is denied` |

## Deteção

A regra `acl_alteracao_perigosa.yml` dispara com o evento **4724** (reposição de password) em que o alvo é privilegiado e o autor não é helpdesk autorizado. Depois da correção, uma tentativa como a do AT-03 é **bloqueada pela ACL antes de gerar um 4724 de sucesso** — a reposição não chega a acontecer. A regra continua a valer como rede de segurança: se o direito fosse reposto por engano, um 4724 anómalo voltaria a disparar.

## Risco que fica

- **A correção é cirúrgica:** remove um ACE específico. Podem existir **outras ACLs perigosas** no domínio que não foram tocadas.
- **Recomendação seguinte:** rever todas as ACLs com o **BloodHound** (caminhos `ForceChangePassword`, `GenericAll`, `WriteDacl`, etc.) e aplicar o modelo de níveis (tiering) da Microsoft — contas de administração (Tier 0/1) nunca geridas por grupos de suporte de utilizadores.
- **Processo:** o suporte deve repor passwords de contas privilegiadas por um fluxo com aprovação, não por um direito permanente de grupo.

## Comandos

> Os comandos `ansible`/`ansible-playbook` correm no **Mac**, a partir de `lab/ansible/` e com o `.venv` (ex.: `../../.venv/bin/ansible-playbook ...`); os de ataque (`net rpc password`, `impacket-*`, `hashcat`) correm no **Kali**.

```bash
# Atacar (AT-03, a partir do Kali, como svc-backup)
net rpc password "adm.ti" '<nova>' -U 'ribeira.test/svc-backup' -S dc01.ribeira.test

# Verificar a ACL (no Mac, via Ansible como Administrator)
ansible DC01 -i inventory.yml -m ansible.windows.win_shell \
  -a '$m = dsacls "CN=adm.ti,OU=TI,DC=ribeira,DC=test" | Select-String Suporte-TI; if ($m) { "ACE-PRESENTE"; $m } else { "ACE-REMOVIDO" }'

# Corrigir
ansible-playbook -i inventory.yml site.yml --tags vuln_002 --limit DC01

# Re-testar (repetir o ataque → Access Denied)
net rpc password "adm.ti" '<irrelevante>' -U 'ribeira.test/svc-backup' -S dc01.ribeira.test
```
