# H-04 · Protocolos sem proteção — LLMNR/NBT-NS/MDNS + NTLMv1

| | |
| --- | --- |
| **Vulnerabilidade** | VULN-004 |
| **Passo de ataque** | [`attack/AT-05-llmnr-ntlmv1.md`](../attack/AT-05-llmnr-ntlmv1.md) |
| **Técnica ATT&CK** | T1557.001 Adversary-in-the-Middle: LLMNR/NBT-NS Poisoning |
| **Gravidade antes** | CVSS 3.1 = **6.4 (Média)** — `AV:A/AC:H/PR:N/UI:R/S:U/C:H/I:H/A:N` |
| **Gravidade depois** | este vetor: CVSS 3.1 **0.0** (protocolos desligados no WS01) · risco residual **Baixo** (falta aplicar por GPO a todo o domínio) |
| **Estado** | Provada (re-teste ao vivo, 2026-12-04) |

## O que mudou

Os protocolos de resolução de nomes por difusão (sem autenticação) ficam desligados no WS01, e o NTLM é endurecido:

- **LLMNR** desligado (`EnableMulticast=0`).
- **NBT-NS** desligado em todas as placas (`NetbiosOptions=2`).
- **MDNS** desligado (`EnableMDNS=0`).
- **NTLMv1** recusado — só NTLMv2 (`LmCompatibilityLevel=5`).

Na role `misconfigurations` ([bloco VULN-004](../lab/ansible/roles/misconfigurations/tasks/main.yml)), com `ribeira_weak_vuln_004: false`. Aplicação: `ansible-playbook site.yml --tags vuln_004 --limit WS01`, **seguida de reinício** do WS01 (o NBT-NS e o MDNS só passam a valer no arranque).

## Lição deste bloco: a prova de configuração não chegou

Este é o passo mais instrutivo da semana. A primeira versão da correção (LLMNR + NBT-NS + NTLMv1) passava na **prova de configuração** — o registo mostrava tudo "desligado". Mas o **teste comportamental com o Responder apanhou duas falhas** que a configuração escondia:

1. **NBT-NS continuava a envenenar.** O registo dizia `NetbiosOptions=2`, mas a WS01 ainda enviava pedidos NBT-NS — a definição **só faz efeito depois de reiniciar**.
2. **MDNS nunca tinha sido coberto.** A correção original só tratava LLMNR e NBT-NS; o MDNS (resolução `.local`) ficava ligado e envenenável.

A correção foi então **reforçada** (acrescentada a desativação do MDNS à role) e aplicada com **reinício**. Só depois o Responder ficou mudo. É a prova prática de que *"uma correção sem re-teste é só uma opinião"*.

## Re-teste

| | Antes (VULN-004 ativa) | 1ª correção (LLMNR só, sem reboot) | Correção completa (+MDNS, +reboot) |
| --- | --- | --- | --- |
| Config (LLMNR/MDNS/NBT/NTLM) | 1 / lig. / 1 / 2 | 0 / **lig.** / 2* / 5 | **0 / 0 / 2 / 5** |
| Responder a `\\srvfiles` | poison LLMNR+NBT-NS+MDNS | **ainda NBT-NS + MDNS** | **silêncio total** |
| `Test-Path \\srvfiles` | — | Access denied (envenenado) | **False** (não resolve) |

\* NetbiosOptions no registo = 2, mas ainda ativo em runtime até ao reinício.

Evidência em [`hardening/evidence/H-04/`](evidence/H-04/):

| Ficheiro | O que mostra |
| --- | --- |
| `01-antes-protocolos.png` | LLMNR=1, NTLMv1 permitido (Lm=2), NBT-NS=1 |
| `04-responder-fix-incompleto.png` | **a lacuna**: Responder ainda a envenenar NBT-NS + MDNS |
| `02-corrigir-playbook.png` | playbook com a tarefa nova `VULN-004 \| MDNS` |
| `03-depois-protocolos.png` | LLMNR=0, MDNS=0, Lm=5, NBT-NS=2,2 |
| `05-responder-silencio.png` | Responder em silêncio após a correção completa |
| `06-depois-testpath.png` | `Test-Path \\srvfiles` → `False` (nome já não resolve) |

## Deteção

Esta é a vulnerabilidade do **ponto cego assumido** (ver [`detections/README.md`](../detections/README.md)): a captura por LLMNR/NBT-NS/MDNS é um ataque de rede, sem evento limpo do lado do Windows. Por isso **não há regra Sigma** — a defesa é **preventiva** (desligar os protocolos), não baseada em deteção. Onde houver monitorização de rede, o sinal é um host a responder a nomes que não lhe pertencem.

## Risco que fica

- **Aplicação por máquina, não por domínio.** A correção foi aplicada ao WS01 (`--limit WS01`) escrevendo diretamente no registo. Em produção, isto faz-se por **GPO** (política de grupo) para **todas** as máquinas do domínio, de uma vez — é o que o registo de vulnerabilidades recomenda.
- **Defesas em profundidade que seguraram o ataque no AT-05** (e que não se devem assumir como garantidas): NTLMv2 forte, assinatura SMB obrigatória no DC, e o Windows 11 moderno que já removeu o NTLMv1. A correção certa não depende destas — desliga os protocolos na origem.

## Comandos

> Os comandos `ansible` correm no **Mac**, a partir de `lab/ansible/` e com o `.venv`; o Responder corre no **Kali**.

```bash
# Verificar os protocolos no WS01 (no Mac, via Ansible como Administrator)
ansible WS01 -i inventory.yml -m ansible.windows.win_shell -a '$llmnr=(Get-ItemProperty "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient" -Name EnableMulticast -EA SilentlyContinue).EnableMulticast; $mdns=(Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters" -Name EnableMDNS -EA SilentlyContinue).EnableMDNS; $lm=(Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa" -Name LmCompatibilityLevel -EA SilentlyContinue).LmCompatibilityLevel; "LLMNR=$llmnr MDNS=$mdns Lm=$lm"'

# Corrigir (+ reiniciar, obrigatório para o NBT-NS/MDNS pegarem)
ansible-playbook -i inventory.yml site.yml --tags vuln_004 --limit WS01
ansible WS01 -i inventory.yml -m ansible.windows.win_reboot

# Re-testar (no Kali: Responder à escuta; no Mac: disparar a resolução de nome)
sudo responder -I eth0
ansible WS01 -i inventory.yml -m ansible.windows.win_shell -a 'Test-Path \\srvfiles\x'
# antes: Responder envenena srvfiles | depois: Responder em silêncio, Test-Path = False
```
