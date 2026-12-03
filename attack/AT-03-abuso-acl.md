# AT-03 · Abuso de ACL — tomar a adm.ti

> Terceiro passo da cadeia. Só no laboratório.

| | |
| --- | --- |
| **Vulnerabilidade ligada** | VULN-002 (ACL perigosa: Suporte-TI com ForceChangePassword sobre adm.ti) |
| **Técnica ATT&CK** | T1098 Account Manipulation (https://attack.mitre.org/techniques/T1098/) |
| **Tática** | TA0004 Privilege Escalation · TA0003 Persistence |
| **Máquina de origem → destino** | KALI → DC01 (192.168.64.10) |
| **Data e hora (UTC)** | 2026-11-29, 14:12:19–14:12:23 |
| **Cópia limpa usada** | Laboratório ao vivo (reversível via Ansible) |

## Objetivo

Usar as credenciais da `svc-backup` (obtidas no AT-02) para tomar conta de uma conta de administração de TI, a `adm.ti`, explorando um direito perigoso que o grupo `Suporte-TI` tem sobre ela.

## Ponto de partida

Credenciais da `svc-backup`, membro do **Suporte-TI**. Do reconhecimento (AT-01) sabíamos que a `adm.ti` está no `Admins-TI` e que o `Suporte-TI` tem direitos sobre ela.

## O que fizeste

**Porque funciona:** no AD, cada objeto tem uma lista de controlo de acessos (ACL). Alguém deu ao `Suporte-TI` o direito **ForceChangePassword** sobre a `adm.ti` — a ideia inofensiva de "o suporte ajuda a redefinir passwords". Mas esse direito permite *repor* a password **sem conhecer a antiga**. Quem controlar uma conta do `Suporte-TI` pode, por isso, definir uma password nova para a `adm.ti` e entrar como ela.

1. **Repor a password** — autenticado como `svc-backup`, defini uma password nova na `adm.ti`:

   ```text
   net rpc password "adm.ti" '********' -U 'ribeira.test/svc-backup%********' -S dc01.ribeira.test
   -> sem saída = sucesso
   ```

2. **Confirmar o controlo** — autentiquei-me como `adm.ti` com a password que acabara de definir:

   ```text
   nxc smb dc01.ribeira.test -u adm.ti -p '********'
   -> [+] ribeira.test\adm.ti
   ```

   Sem `(Pwn3d!)`: a `adm.ti` não é administradora local no DC01.

## Resultado

A conta **adm.ti** passa a estar sob controlo do atacante. A cadeia já vai de uma funcionária sem privilégios até à conta de administração de TI: `ana.teste` → (Kerberoasting) `svc-backup` → (ForceChangePassword) `adm.ti`. O que a `adm.ti` desbloqueia na prática (administração da WS01) confirma-se nos passos AT-05/AT-06, quando a WS01 estiver acessível.

**Lição central:** direitos de ACL mal atribuídos são escalada de privilégios silenciosa. "Deixar o suporte redefinir passwords" parece razoável, mas `ForceChangePassword` sobre uma conta privilegiada entrega essa conta a qualquer membro do grupo de suporte — ou a quem comprometer um deles.

## Evidência

Em `attack/evidence/AT-03/` (passwords redigidas):

| Ficheiro | O que mostra |
| --- | --- |
| `01-reset.txt` | reposição da password via `net rpc password` e confirmação de login como adm.ti |

## O que o defensor vê

| Onde | Evento | O que mostra |
| --- | --- | --- |
| DC01, Security | **4724** | tentativa de repor a password de uma conta — autor: `svc-backup`, alvo: `adm.ti` |
| DC01, Security | **4738** | conta de utilizador alterada (`adm.ti`) |

O sinal claro é o **4724 em que o autor e o alvo não combinam com o padrão normal**: uma conta de serviço (`svc-backup`) a repor a password de uma conta de administração (`adm.ti`). Em funcionamento normal, quem repõe passwords é o helpdesk sobre contas de utilizador comuns, não uma conta de serviço sobre um admin. Janela a exportar: **14:12:19–14:12:23 WET**.

## Deteção e correção

- **Regra Sigma:** `detections/sigma/acl_alteracao_perigosa.yml` (estado: feita e testada — make check 8/8, CI verde) — 4724/4738 em que o alvo é uma conta privilegiada e o autor não é helpdesk autorizado.
- **Correção:** `hardening/` (semana 4) — remover o `ForceChangePassword` do `Suporte-TI` sobre a `adm.ti`; separar contas de administração das que o suporte pode gerir; rever as ACL com BloodHound.
- **Re-teste:** repetir o `net rpc password` como `svc-backup` e confirmar que já é recusado (acesso negado).
