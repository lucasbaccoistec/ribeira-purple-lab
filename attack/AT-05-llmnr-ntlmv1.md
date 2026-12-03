# AT-05 · LLMNR/NBT-NS poisoning — captura de credenciais

> Quinto passo da cadeia. Só no laboratório.

| | |
| --- | --- |
| **Vulnerabilidade ligada** | VULN-004 (LLMNR/NBT-NS ativos + NTLMv1 pretendido via LmCompatibilityLevel=2) |
| **Técnica ATT&CK** | T1557.001 Adversary-in-the-Middle: LLMNR/NBT-NS Poisoning and SMB Relay (https://attack.mitre.org/techniques/T1557/001/) |
| **Tática** | TA0006 Credential Access · TA0009 Collection |
| **Máquina de origem → destino** | KALI (192.168.64.7) ↔ WS01 (192.168.64.5) |
| **Data e hora (UTC)** | 2026-11-29, 14:28–15:05 (captura ~15:02) |
| **Cópia limpa usada** | Laboratório ao vivo |

## Objetivo

Capturar credenciais de um utilizador do domínio sem tocar no DC nem na WS01 — apenas por estar na mesma rede e envenenar os pedidos de resolução de nomes.

## Ponto de partida

Acesso de rede ao segmento do laboratório (o atacante não precisa de nenhuma credencial para começar) e uma sessão de um funcionário (`bruno.costa`) na WS01 para gerar tráfego.

## O que fizeste

**Porque funciona:** quando o Windows procura um nome de máquina e o DNS falha, ele recorre a **LLMNR** e **NBT-NS** — protocolos que perguntam "quem é este nome?" por difusão na rede local, sem autenticação. Qualquer máquina pode responder "sou eu". O Responder faz exatamente isso: responde a tudo, e quando a vítima tenta ligar-se (SMB), entrega o hash da password do utilizador.

1. **Armar** — o Responder a escutar na `eth0`, com desafio fixo (`1122334455667788`) para o caso de aparecer NTLMv1.

2. **Disparar** — na WS01, em sessão de `bruno.costa`, tentei abrir `\\srvfiles` (nome inexistente, sem pontos, para cair no LLMNR/NBT-NS). O Windows pediu credenciais de rede (ver evidência) — mas o hash já tinha sido enviado automaticamente antes desse pedido.

3. **Capturar** — o Responder envenenou e apanhou:

   ```text
   [LLMNR] Poisoned answer sent to 192.168.64.5 for name srvfiles
   [SMB] NTLMv2-SSP Username : RIBEIRA\bruno.costa
   ```

4. **Partir (tentativa)** — a rockyou (14M) e uma lista dirigida (532 candidatos) **não** partiram o hash: a password do `bruno.costa` não é um padrão fraco.

## Resultado

A captura **funcionou sempre** — a credencial de um utilizador do domínio caiu no Kali só por um utilizador ter escrito mal um nome. Mas o aproveitamento foi limitado por três camadas independentes, e isso é o mais interessante deste passo:

- **NTLMv1 não apareceu.** A WS01 é Windows 11 build **26300**, que **removeu o NTLMv1 do sistema operativo**. O `LmCompatibilityLevel=2` da VULN-004 está lá e correto, mas o SO ignora-o e envia sempre NTLMv2. Metade da vulnerabilidade é anulada pelo próprio Windows moderno.
- **O NTLMv2 resistiu.** A password do `bruno.costa` não caiu offline (ao contrário da `svc-backup`).
- **O relay está bloqueado.** O DC tem assinatura SMB ativa (`signing:True`), por isso não se pode reencaminhar a autenticação capturada para o DC.

**Lição central:** o LLMNR/NBT-NS é um risco que não se deteta bem — previne-se. A captura é inevitável se os protocolos estiverem ligados; o que a impede de virar comprometimento são as *outras* camadas (OS atualizado, passwords fortes, assinatura SMB). Tirar qualquer uma delas — uma conta fraca, um Windows antigo, SMB sem assinatura — e a mesma captura leva a *game over*. A correção certa é **desligar o LLMNR e o NBT-NS**, não confiar que as outras camadas aguentam.

## Evidência

Em `attack/evidence/AT-05/` (hash redigido):

| Ficheiro | O que mostra |
| --- | --- |
| `01-captura.txt` | Responder a envenenar o LLMNR e a capturar o hash do `bruno.costa` |
| `02-ws01-pedido-credenciais.png` | o lado da vítima: a WS01 a pedir credenciais para `srvfiles` |
| `03-crack.txt` | rockyou e lista dirigida — ambas sem partir (NTLMv2 resistiu) |

## O que o defensor vê

| Onde | Evento | O que mostra |
| --- | --- | --- |
| Rede | tráfego LLMNR/NBT-NS | respostas de um host inesperado (192.168.64.7) a pedidos de nome — sinal de envenenamento |
| WS01 | — | a autenticação acontece contra o servidor malicioso; o host não gera um evento de segurança claro |

**Ponto cego:** a captura por LLMNR é, no essencial, invisível ao registo de eventos do Windows — é um ataque de rede. É por isso que a defesa é **preventiva** (desligar os protocolos), e não baseada em deteção. Onde houver monitorização de rede, o sinal é um host a responder a nomes que não lhe pertencem.

## Deteção e correção

- **Regra Sigma:** `detections/sigma/llmnr_nbtns.yml` (estado: ponto cego assumido — sem regra; ver detections/README.md) — deteção fraca no host; depende de auditoria NTLM (8004) ou de monitorização de rede. Documentar como *blind spot* assumido.
- **Correção:** `hardening/` (semana 4) — desligar LLMNR (GPO *Turn off multicast name resolution*) e NBT-NS (nos adaptadores), e manter a assinatura SMB obrigatória. O NTLMv1 já está removido pelo SO, mas não se deve depender disso.
- **Re-teste:** repetir o Responder depois da correção e confirmar que a WS01 já não responde a `\\srvfiles` (sem captura).
