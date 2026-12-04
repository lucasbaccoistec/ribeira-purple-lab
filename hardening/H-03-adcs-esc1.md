# H-03 · AD CS ESC1 — modelo RibeiraVPN

| | |
| --- | --- |
| **Vulnerabilidade** | VULN-003 |
| **Passo de ataque** | [`attack/AT-04-adcs-esc1.md`](../attack/AT-04-adcs-esc1.md) |
| **Técnica ATT&CK** | T1649 Steal or Forge Authentication Certificates |
| **Gravidade antes** | CVSS 3.1 = **9.9 (Crítica)** — `AV:N/AC:L/PR:L/UI:N/S:C/C:H/I:H/A:H` |
| **Gravidade depois** | este vetor: CVSS 3.1 **0.0** (ESC1 fechado) · risco residual **Baixo** (inscrição ainda aberta, sem aprovação de gestor) |
| **Estado** | Provada (re-teste ao vivo, 2026-12-04) |

## O que mudou

O modelo de certificado `RibeiraVPN` tinha o *Enrollee Supplies Subject* ligado: o requerente escolhia o nome (subject/SAN) do certificado, podendo pedir um "em nome do" Administrator. A correção troca a flag do nome: o subject passa a ser **construído a partir do AD** (a identidade de quem pede), não do pedido.

Na role `misconfigurations` ([tarefa "VULN-003 | Modelo de certificado"](../lab/ansible/roles/misconfigurations/tasks/main.yml)), com `ribeira_weak_vuln_003: false`: o `certificate_name_flag` passa de `['enrollee_supplies_subject']` para `['subject_require_directory_path', 'subject_alt_require_upn']`. No AD isto vê-se no atributo `msPKI-Certificate-Name-Flag`: o bit `ENROLLEE_SUPPLIES_SUBJECT` (`0x1`) deixa de estar ligado. Aplicação: `ansible-playbook site.yml --tags vuln_003 --limit DC01`.

## Re-teste

| | Antes (VULN-003 ativa) | Depois (corrigida) |
| --- | --- | --- |
| `msPKI-Certificate-Name-Flag` | `1` → `ENROLLEE_SUPPLIES_SUBJECT` ligado | `0x82000000` → desligado |
| `certipy find -vulnerable` | `RibeiraVPN` marcado **ESC1** (AT-04) | **0 modelos vulneráveis** encontrados |

Como o requerente já não escolhe o nome, não há forma de pedir um certificado "em nome do" Administrator. A própria ferramenta do atacante (`certipy`) confirma que não há mais ESC1.

Evidência em [`hardening/evidence/H-03/`](evidence/H-03/):

| Ficheiro | O que mostra |
| --- | --- |
| `01-antes-flag-esc1.png` | `Flag=1` → `ENROLLEE_SUPPLIES_SUBJECT: LIGADO (ESC1)` |
| `02-corrigir-playbook.png` | playbook: `VULN-003 — CORRIGIDA (nome a partir do AD)` |
| `03-depois-flag-corrigido.png` | `Flag=-2113929216` (`0x82000000`) → desligado |
| `04-depois-certipy-sem-esc1.png` | `certipy find -vulnerable` → nenhum modelo vulnerável |

## Deteção

A regra `adcs_esc1_pedido.yml` dispara com os eventos **4886/4887** (pedido/emissão de certificado) em que o requerente difere do subject. Depois da correção, o subject é sempre o do requerente, por isso o padrão "quem pede ≠ quem o certificado identifica" deixa de poder acontecer de forma legítima. A regra continua a valer como rede de segurança.

## Risco que fica

A correção fecha o **ESC1**, mas é cirúrgica — mexe só na flag do nome. Fica por fazer, e é recomendado:

- **Restringir a inscrição.** O modelo continua a poder ser pedido por utilizadores do domínio (o `certipy` mostra `Enroll: Authenticated Users` na CA). Limitar a inscrição a um grupo específico (ex.: `VPN-Users`).
- **Exigir aprovação de gestor** (*CA certificate manager approval*) para a emissão, de modo a haver um humano no circuito.
- **Rever os outros vetores de AD CS** (ESC2–ESC8) com o `certipy find`, e ativar a imposição forte de mapeamento (`StrongCertificateBindingEnforcement`) já aplicada pelo KB5014754.

Estas três estão previstas na coluna "Correção" do registo; a correção atual implementa a primeira (o nome a partir do AD), que é a que fecha o ESC1. As restantes são defesa em profundidade e podem ser acrescentadas à role.

## Comandos

> Os comandos `ansible` correm no **Mac**, a partir de `lab/ansible/` e com o `.venv` (ex.: `../../.venv/bin/ansible ...`); os de ataque (`impacket-getTGT`, `certipy-ad`) correm no **Kali**.

```bash
# Verificar a flag do modelo (no Mac, via Ansible como Administrator)
ansible DC01 -i inventory.yml -m ansible.windows.win_shell -a '$c=(Get-ADRootDSE).configurationNamingContext; $t=Get-ADObject "CN=RibeiraVPN,CN=Certificate Templates,CN=Public Key Services,CN=Services,$c" -Properties msPKI-Certificate-Name-Flag; if ($t."msPKI-Certificate-Name-Flag" -band 0x1) { "ESC1 ligado" } else { "corrigido" }'

# Corrigir
ansible-playbook -i inventory.yml site.yml --tags vuln_003 --limit DC01

# Re-testar (no Kali, com bilhete Kerberos para não expor a password)
impacket-getTGT ribeira.test/ana.teste
export KRB5CCNAME=$HOME/ana.teste.ccache
certipy-ad find -k -no-pass -dc-host dc01.ribeira.test -dc-ip 192.168.64.10 -ns 192.168.64.10 -vulnerable -stdout
# antes: RibeiraVPN marcado ESC1 | depois: 0 modelos vulneráveis
```
