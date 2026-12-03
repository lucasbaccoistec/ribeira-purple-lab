# H-01 · Kerberoasting da svc-backup (password fraca + RC4)

| | |
| --- | --- |
| **Vulnerabilidade** | VULN-001 |
| **Passo de ataque** | [`attack/AT-02-kerberoasting.md`](../attack/AT-02-kerberoasting.md) |
| **Técnica ATT&CK** | T1558.003 Kerberoasting |
| **Gravidade antes** | CVSS 3.1 = **8.8 (Alta)** — `AV:N/AC:L/PR:L/UI:N/S:U/C:H/I:H/A:H` |
| **Gravidade depois** | CVSS 3.1 = **3.1 (Baixa)** — `AV:N/AC:H/PR:L/UI:N/S:U/C:L/I:N/A:N` |
| **Estado** | Provada (re-teste ao vivo, 2026-12-03) |

## O que mudou

Duas mudanças na conta de serviço `svc-backup`, ambas na role `misconfigurations` do Ansible, com o interruptor `ribeira_weak_vuln_001: false` em [`lab/ansible/group_vars/all.yml`](../lab/ansible/group_vars/all.yml):

1. **Cifra:** `msDS-SupportedEncryptionTypes` passou de **4** (só RC4) para **24** (AES128 + AES256, sem RC4). O controlador de domínio deixa de emitir tickets RC4 para a conta.
2. **Palavra-passe:** de um padrão curto ("estação + ano") para **44 caracteres aleatórios** (`openssl rand -base64 33`, lida do ambiente, nunca no Git). Como é uma conta de serviço, ninguém a escreve à mão — é isso que permite ter uma password impossível de adivinhar.

Aplicação: `ansible-playbook site.yml --tags vuln_001 --limit DC01`. A conta e o SPN continuam a existir (o serviço precisa deles); a correção protege a conta, não a apaga.

## Re-teste

Repeti o AT-02 exatamente nas mesmas condições (mesmo atacante `ana.teste`, mesmo DC, mesmas listas de palavras), a partir do Kali.

| | Antes (VULN-001 ativa) | Depois (corrigida) |
| --- | --- | --- |
| Cifra do ticket | `$krb5tgs$23$` (RC4, etype 23) | `$krb5tgs$18$` (AES256, etype 18) |
| `msDS-SupportedEncryptionTypes` | 4 | 24 |
| Lista dirigida `padroes-pt.txt` (288) | **partiu em <1 s** | `Exhausted`, **0/1** recuperadas |
| Lista `corp-pt.txt` (532) | — | `Exhausted`, **0/1** recuperadas |
| `rockyou.txt` (~14 M) | 0 (já não partia) | não aplicável (AES; sem RAM na VM) |

As mesmas 820 candidatas que no AT-02 continham o padrão da password passaram todas sem uma única quebra. A password deixou de ter padrão para apanhar.

Evidência em [`hardening/evidence/H-01/`](evidence/H-01/):

| Ficheiro | O que mostra |
| --- | --- |
| `01-antes-svc-backup-rc4.png` | conta com `SupportedEncryptionTypes = 4` (só RC4) |
| `02-depois-svc-backup-aes.png` | `= 24` (AES) e `PasswordLastSet` do dia da correção |
| `03-crack-padroes-0cracked.png` | hashcat 19700: 288/288, `Exhausted`, 0/1 |
| `04-crack-corp-0cracked.png` | hashcat 19700: 532/532, `Exhausted`, 0/1 |

> Nota de laboratório: a VM do Kali (~1,5 GB de RAM) não arranca o kernel AES256 do hashcat; foi preciso aumentar a RAM da VM. O John deste Kali só lê krb5tgs em RC4, não em AES — por isso o crack do "depois" fez-se com o hashcat (modo 19700).

## Deteção

A regra `kerberoasting_rc4.yml` dispara com o `TicketEncryptionType 0x17` (RC4). **Depois da correção deixa de disparar neste ataque — e isso está correto:** como a conta já não aceita RC4, o atacante recebe um ticket AES, que é tráfego legítimo e indistinguível de um pedido normal. A regra calada aqui significa que **o caminho eficiente do ataque fechou**, não que a deteção falhou.

Fica, porém, um sinal residual útil para o defensor: um pedido 4769 com **RC4 para esta conta** passa a ser impossível de forma legítima, por isso qualquer 4769 RC4 para a `svc-backup` seria agora anómalo — a regra continua a valer como "rede de segurança" caso alguém reative o RC4.

## Risco que fica

- **O pedido do ticket continua a ser possível** (qualquer utilizador autenticado pode pedir um TGS a qualquer SPN — é inerente ao Kerberos). O que a correção remove é a *utilidade* do ticket: AES + password aleatória tornam a quebra inviável.
- **Recomendação seguinte (defesa em profundidade):** migrar a `svc-backup` para uma **gMSA** (Group Managed Service Account), em que o próprio AD gere e roda a password automaticamente (128 caracteres, muda sozinha). Elimina o risco humano de a password voltar a ser fraca e fecha de vez este tipo de achado.
- **Ligação à cadeia:** a `svc-backup` é membro do `Suporte-TI`, que tem a ACL perigosa sobre a `adm.ti` (VULN-002). Corrigir a password fecha a *entrada* por Kerberoasting, mas o abuso de ACL trata-se na H-02.

## Comandos

> Os comandos `ansible`/`ansible-playbook` correm no **Mac**, a partir de `lab/ansible/` e com o `.venv` (ex.: `../../.venv/bin/ansible-playbook ...`); os de ataque (`net rpc password`, `impacket-*`, `hashcat`) correm no **Kali**.

```bash
# Atacar (AT-02, a partir do Kali, como ana.teste)
impacket-GetUserSPNs -dc-ip 192.168.64.10 -request -outputfile h01.hash ribeira.test/ana.teste

# Verificar a cifra da conta (no Mac, via Ansible como Administrator)
ansible DC01 -i inventory.yml -m ansible.windows.win_shell \
  -a "Get-ADUser svc-backup -Properties msDS-SupportedEncryptionTypes,PasswordLastSet | Format-List"
# antes: SupportedEncryptionTypes = 4 (RC4) | depois: = 24 (AES)

# Corrigir (password forte lida do ambiente, nunca no Git)
export RIBEIRA_SVC_STRONG_PASSWORD="$(openssl rand -base64 33)"
ansible-playbook -i inventory.yml site.yml --tags vuln_001 --limit DC01

# Re-testar (partir o ticket AES256 com as mesmas listas do AT-02)
hashcat -m 19700 h01.hash /home/lab/padroes-pt.txt   # Exhausted, 0/1
hashcat -m 19700 h01.hash /home/lab/corp-pt.txt      # Exhausted, 0/1
```
