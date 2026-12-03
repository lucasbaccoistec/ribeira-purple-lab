# AT-04 · AD CS ESC1 — certificado de Administrator

> Quarto passo da cadeia (caminho independente até Domain Admin). Só no laboratório.

| | |
| --- | --- |
| **Vulnerabilidade ligada** | VULN-003 (modelo de certificado `RibeiraVPN` vulnerável a ESC1) |
| **Técnica ATT&CK** | T1649 Steal or Forge Authentication Certificates (https://attack.mitre.org/techniques/T1649/) |
| **Tática** | TA0006 Credential Access · TA0004 Privilege Escalation |
| **Máquina de origem → destino** | KALI → DC01 (192.168.64.10) |
| **Data e hora (UTC)** | 2026-11-29, 14:20:40–14:21:32 |
| **Cópia limpa usada** | Laboratório ao vivo |

## Objetivo

A partir de uma conta de utilizador normal (`ana.teste`), obter um certificado que o AD aceite como prova de identidade do **Administrator**, e usá-lo para ganhar controlo do domínio — sem conhecer nenhuma password privilegiada.

## Ponto de partida

Apenas a credencial da `ana.teste`. Este passo **não** depende dos AT-02/AT-03: é um atalho paralelo, que demonstra que uma única má configuração no AD CS chega para comprometer o domínio.

## O que fizeste

**Porque funciona (ESC1):** o modelo `RibeiraVPN` junta quatro condições perigosas — qualquer utilizador do domínio se pode inscrever, o requerente **escolhe o subject** do certificado (*Enrollee Supplies Subject*), o certificado serve para **autenticação de cliente**, e **não há aprovação** de gestor. Juntas, deixam um utilizador normal pedir um certificado "em nome de" qualquer conta, incluindo o Administrator.

1. **Encontrar** — o Certipy assinalou o `RibeiraVPN` como `ESC1` (evidência `01-find.txt`).

2. **Pedir** — pedi um certificado com o UPN do Administrator. O primeiro pedido autenticou mas o **login falhou**:

   ```text
   KDC_ERROR_CLIENT_NOT_TRUSTED (Reserved for PKINIT)
   ```

   **Defesa real encontrada:** desde o patch KB5014754 (2022), um DC atualizado exige que o certificado carregue também o **SID** da conta, não só o nome. Sem o SID, recusa o PKINIT. Vale a pena realçar isto no relatório — o AD atualizado mitiga a versão "ingénua" do ESC1.

3. **Contornar** — descobri o SID do domínio (como `ana.teste`) e repeti o pedido com o SID do Administrator (RID 500) embutido:

   ```text
   certipy-ad req ... -upn 'administrator@ribeira.test' -sid 'S-1-5-21-...-500'
   -> Certificate object SID is 'S-1-5-21-...-500'  |  administrator.pfx
   ```

4. **Autenticar e provar** — o certificado com SID já foi aceite; recuperei o TGT e o NT hash do Administrator, e confirmei controlo do DC por *pass-the-hash*:

   ```text
   certipy-ad auth -pfx administrator.pfx ...  -> Got TGT / Got hash for 'administrator'
   nxc smb dc01.ribeira.test -u administrator -H ********  -> (Pwn3d!)
   ```

## Resultado

**Domain Admin** a partir de uma conta sem privilégios, em minutos. O atacante tem agora o NT hash do Administrator e controlo administrativo do Controlador de Domínio. Este é o caminho mais curto da cadeia: não precisou do Kerberoasting nem do abuso de ACL.

**Lição central:** o AD CS é uma autoridade de identidade. Um modelo que deixa o requerente escolher quem é, e que serve para autenticação, é equivalente a entregar a chave mestra. A mitigação de SID (KB5014754) ajuda, mas não substitui corrigir o modelo — um atacante contorna-a quando pode indicar o SID.

## Evidência

Em `attack/evidence/AT-04/` (hash, SID completo e `.pfx` fora do repositório):

| Ficheiro | O que mostra |
| --- | --- |
| `01-find.txt` | Certipy a identificar o `RibeiraVPN` como ESC1 |
| `02-exploit.txt` | pedido com SID, autenticação PKINIT e confirmação `(Pwn3d!)` |

## O que o defensor vê

| Onde | Evento | O que mostra |
| --- | --- | --- |
| DC01 (CA), Security | **4886** | pedido de certificado — *Requester*: `ana.teste` |
| DC01 (CA), Security | **4887** | certificado **emitido** — Requester `ana.teste`, mas **Subject/UPN = administrator** |
| DC01, Security | **4768** | pedido de TGT por certificado (PKINIT) para `administrator` |

O sinal de ouro é o **4887 em que quem pede (`ana.teste`) não é quem o certificado identifica (`administrator`)**. Em uso normal, um utilizador pede certificados para si próprio. Janela a exportar: **14:20:40–14:21:32 WET**.

## Deteção e correção

- **Regra Sigma:** `detections/sigma/adcs_esc1_pedido.yml` (estado: feita e testada — make check 8/8, CI verde) — 4886/4887 em que o requerente difere do subject, ou emissão do modelo `RibeiraVPN` para contas privilegiadas.
- **Correção:** `hardening/` (semana 4) — tirar o *Enrollee Supplies Subject* do modelo, exigir aprovação de gestor, restringir a inscrição a quem precisa, e ativar a imposição forte de mapeamento (*StrongCertificateBindingEnforcement*).
- **Re-teste:** repetir o `certipy req` como `ana.teste` e confirmar que o pedido com UPN de administrator é recusado.
