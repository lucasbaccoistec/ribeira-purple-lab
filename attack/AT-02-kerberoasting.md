# AT-02 · Kerberoasting da svc-backup

> Segundo passo da cadeia. Só no laboratório.

| | |
| --- | --- |
| **Vulnerabilidade ligada** | VULN-001 (conta de serviço com SPN, password fraca, só RC4) |
| **Técnica ATT&CK** | T1558.003 Steal or Forge Kerberos Tickets: Kerberoasting (https://attack.mitre.org/techniques/T1558/003/) |
| **Tática** | TA0006 Credential Access |
| **Máquina de origem → destino** | KALI → DC01 (192.168.64.10) |
| **Data e hora (UTC)** | 2026-11-29, pedido às 13:56:18–13:56:38 |
| **Cópia limpa usada** | Laboratório ao vivo |

## Objetivo

Obter as credenciais de uma conta de serviço sem a tocar: pedir um ticket Kerberos para o seu serviço e partir a password *offline*, no Kali, sem mais interação com o DC.

## Ponto de partida

Credencial da `ana.teste` (do AT-01). Do reconhecimento já sabíamos que a `svc-backup` é uma conta de serviço com um SPN registado — logo, kerberoastable.

## O que fizeste

**Porque funciona:** no Kerberos, qualquer utilizador autenticado pode pedir ao DC um ticket de serviço (TGS) para qualquer SPN. Esse ticket vem, em parte, cifrado com a *hash da password da conta de serviço*. Quem apanha o ticket pode tentar adivinhar essa password offline, à velocidade que o seu hardware permitir, sem gerar mais ruído no domínio nem arriscar bloqueios de conta.

1. **Pedir o ticket** — o Impacket listou as contas com SPN e pediu o TGS da svc-backup:

   ```text
   impacket-GetUserSPNs -dc-ip 192.168.64.10 -request -outputfile at02-kerberoast.hash \
       ribeira.test/ana.teste:'********'
   -> SPN: MSSQLSvc/backup.ribeira.test:1433  |  svc-backup  |  MemberOf: Suporte-TI
   -> hash $krb5tgs$ guardado em at02-kerberoast.hash  (fica no Kali, não no repositório)
   ```

2. **Partir offline** — duas tentativas, com uma lição no meio:

   | Ataque | Candidatos | Tempo | Resultado |
   | --- | --- | --- | --- |
   | `rockyou.txt` (passwords reais vazadas) | ~14 000 000 | 7 s | 0 partidas |
   | lista dirigida ao padrão estação/empresa + ano | 288 | <1 s | **partida** |

   A rockyou não apanhou nada: a password não é uma password *vazada*, é um *padrão*. Uma lista dirigida de 288 candidatos (estações e meses em português, o nome da empresa, anos 2019–2026) partiu-a de imediato.

## Resultado

As credenciais da **svc-backup** passam a estar em poder do atacante. O valor real não entra no repositório; é uma password de padrão "estação + ano". Como a `svc-backup` é membro do **Suporte-TI**, este passo abre diretamente o AT-03: o abuso da ACL que o Suporte-TI tem sobre a `adm.ti`.

**Lição central:** o comprimento não chega. Uma password previsível cai a um ataque dirigido de centenas de tentativas mesmo resistindo a 14 milhões de passwords reais. Contas de serviço são o alvo preferido porque raramente mudam de password e muitas vezes têm privilégios a mais.

## Evidência

Em `attack/evidence/AT-02/` (hash e password reais fora do repositório):

| Ficheiro | O que mostra |
| --- | --- |
| `01-getuserspns.txt` | descoberta do SPN e pedido do ticket; confirma svc-backup ∈ Suporte-TI |
| `02-crack.txt` | rockyou (0 em 7 s) vs lista dirigida (partida em <1 s) |

## O que o defensor vê

| Onde | Evento | O que mostra |
| --- | --- | --- |
| DC01, Security | **4769** (pedido de ticket de serviço Kerberos) | serviço `MSSQLSvc/backup.ribeira.test`, **Ticket Encryption Type 0x17 (RC4)** |

O sinal de Kerberoasting é o **RC4 (0x17)**: num domínio moderno os tickets deviam ser AES (0x12). A conta só aceita RC4 por causa da VULN-001 (`msDS-SupportedEncryptionTypes`), o que torna o ticket mais fácil de partir *e* dá um indicador claro ao defensor. A quebra em si é offline, no Kali — invisível ao DC. Janela a exportar: **13:56:18–13:56:38 WET**.

## Deteção e correção

- **Regra Sigma:** `detections/sigma/kerberoasting_rc4.yml` (estado: feita e testada — make check 8/8, CI verde) — 4769 com `TicketEncryptionType = 0x17`, idealmente filtrando contas de serviço.
- **Correção:** `hardening/` (semana 4) — password longa e aleatória (ou gMSA, geridas pelo AD), forçar AES e desativar RC4, e privilégios mínimos para a conta.
- **Re-teste:** repetir o GetUserSPNs depois da correção e confirmar que o ticket já vem em AES e que a password resiste ao mesmo ataque.
