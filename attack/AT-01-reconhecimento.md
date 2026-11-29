# AT-01 · Reconhecimento do domínio

> Primeiro passo da cadeia. Só no laboratório.

| | |
| --- | --- |
| **Vulnerabilidade ligada** | Nenhuma — é um passo de descoberta (prepara todos os ataques seguintes) |
| **Técnica ATT&CK** | T1018 Remote System Discovery · T1087.002 Account Discovery: Domain Account · T1069.002 Permission Groups Discovery: Domain Groups |
| **Tática** | TA0007 Discovery |
| **Máquina de origem → destino** | KALI → DC01 (192.168.64.10) |
| **Data e hora (UTC)** | 2026-11-29, ~13:42–13:52 |
| **Cópia limpa usada** | Laboratório ao vivo (passo só de leitura, sem alterações) |

## Objetivo

Partindo de uma única credencial roubada de uma funcionária sem privilégios (`ana.teste`), mapear o domínio `ribeira.test`: que máquinas existem, que contas existem e como estão distribuídos os privilégios — para escolher os alvos antes de atacar.

## Ponto de partida

Cenário de *assumed breach*: assume-se que um phishing comprometeu a conta da **ana.teste**, um utilizador normal do domínio. O atacante opera a partir do Kali, na mesma rede do laboratório, apenas com o nome e a palavra-passe dela. Nenhum privilégio administrativo, nenhum acesso prévio a servidores.

## O que fizeste

A ideia foi ir do geral para o particular: primeiro ver *quem responde* na rede, depois *quem existe* no domínio, e por fim *quem tem poder*.

1. **Descoberta de máquinas** — uma varredura SMB à sub-rede, ainda sem autenticar, para encontrar o Controlador de Domínio:

   ```text
   nxc smb 192.168.64.0/24
   -> 192.168.64.10  DC01  Windows Server 2022  (domain:ribeira.test)  (signing:True)
   ```

   O DC01 respondeu em `192.168.64.10`. A WS01 (.5) não respondeu ao SMB (firewall do Windows por omissão ou a arrancar) — nota guardada para os passos que precisam dela (AT-05 e AT-06).

2. **Resolução de nomes** — registei o FQDN do DC no `/etc/hosts` do Kali, para que as ferramentas que precisam do nome completo (Certipy, GetUserSPNs) encontrem o DC:

   ```text
   192.168.64.10  dc01.ribeira.test ribeira.test dc01
   ```

3. **Enumeração de utilizadores** — já autenticado como `ana.teste`, pedi ao DC a lista de contas por LDAP:

   ```text
   nxc smb  dc01.ribeira.test -u ana.teste -p '********'          -> [+] acesso confirmado
   nxc ldap dc01.ribeira.test -u ana.teste -p '********' --users  -> 11 contas
   ```

   Saída completa em `evidence/AT-01/02-nxc-users.txt`. As **descrições das contas** revelaram sozinhas os alvos: *"Conta de serviço do backup SQL"* (`svc-backup`) e *"Administrador de TI"* (`adm.ti`).

4. **Estrutura e membros dos grupos** — a lista de grupos e, depois, os membros dos três grupos que interessam:

   ```text
   nxc ldap ... --groups                 -> grupos próprios: Suporte-TI, Admins-TI, GRP-*
   nxc ldap ... --groups "Suporte-TI"    -> svc-backup
   nxc ldap ... --groups "Admins-TI"     -> adm.ti
   nxc ldap ... --groups "Domain Admins" -> Administrator
   ```

   Saída em `evidence/AT-01/03-nxc-groups.txt` e `04-nxc-membros-grupos.txt`.

## Resultado

Com uma só credencial sem privilégios, o atacante ficou com o mapa completo do domínio e com os alvos escolhidos:

- **`svc-backup`** — conta de serviço (candidata a Kerberoasting), membro de **Suporte-TI**.
- **`adm.ti`** — conta de administração de TI, membro de **Admins-TI**.
- **`Administrator`** — único membro de **Domain Admins** (o topo).

E o esboço da cadeia: partir a `svc-backup` → usar o `Suporte-TI` para dominar a `adm.ti` → e alcançar o domínio pelos caminhos do AD CS (ESC1) e da delegação. A `adm.ti` **não** é Domain Admin — detalhe que define por onde se chega ao topo.

## Evidência

Em `attack/evidence/AT-01/` (palavras-passe redigidas):

| Ficheiro | O que mostra |
| --- | --- |
| `01-nxc-smb-descoberta-dc.png` | varredura SMB a descobrir o DC01 na rede |
| `02-nxc-users.txt` | 11 contas do domínio, com descrições reveladoras |
| `03-nxc-groups.txt` | grupos do domínio, com os grupos próprios do cenário |
| `04-nxc-membros-grupos.txt` | membros de Suporte-TI, Admins-TI e Domain Admins |

## O que o defensor vê

| Onde | Evento | O que mostra |
| --- | --- | --- |
| DC01, Security | 4624 (logon de rede, tipo 3) | `ana.teste` autentica-se a partir do IP do Kali — visível, mas indistinguível de uso legítimo |
| DC01, Security | 4672 / anónimo | a varredura SMB sem autenticação pode gerar logons anónimos |
| DC01 | **(nada por omissão)** | as **consultas LDAP** de enumeração de utilizadores e grupos **não são registadas** sem ativar o *field engineering* / eventos 1644 |

**Ponto cego:** o reconhecimento é, quase todo, invisível. A autenticação aparece, mas a enumeração em si não deixa rasto útil. É por isso que a deteção se foca nos **passos seguintes** (pedidos de tickets, alterações de ACL, pedidos de certificado), não no recon.

## Deteção e correção

- **Regra Sigma:** não aplicável a este passo (sem evento fiável a detetar). A deteção começa no AT-02.
- **Correção:** o recon não se "corrige" — mitiga-se reduzindo o que uma conta normal consegue ver (ex.: descrições de contas sem informação sensível, *LDAP query logging*). Ver `hardening/` na semana 4.
- **Re-teste:** não aplicável.
