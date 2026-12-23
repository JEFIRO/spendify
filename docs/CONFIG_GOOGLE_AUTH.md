# Configurar login com Google

O app usa o **fluxo nativo de ID token**: o `google_sign_in` obtém um ID token no
dispositivo e o entrega ao Supabase via `signInWithIdToken`. Não há redirect de
navegador. Isso muda o que precisa ser configurado — em especial, o `serverClientId`
do app é o Client ID do tipo **Web application**, não o do Android.

Código relevante: `lib/controller/auth_controller/login_controller.dart`.
O client ID agora vem do `.env` (`GOOGLE_SERVER_CLIENT_ID`), não mais fixo no código.

---

## Identificador do app

Definido em 19/12/2026:

```
com.devjefiro.financas
```

Aplicado em `android/app/build.gradle.kts` (`namespace` e `applicationId`), no pacote
dos 3 arquivos `.kt`, no bundle identifier de iOS e macOS e no App Group usado pelo
widget. **Este é o nome do pacote que vai no client Android do Google (passo 2.2).**

"appCarlos" é o codinome do projeto (Carlos é o cliente), por isso não entra no
identificador: o applicationId é permanente depois da publicação na Play Store e
sobreviveria a qualquer nome comercial que o app venha a ter.

Trocar de novo depois de criar o client obriga a criar outro client, porque o OAuth
client do Android fica amarrado ao nome do pacote.

**Pendência:** o namespace `com.devjefiro` assume que a publicação na Play Store sai
pela conta do desenvolvedor. Se a listagem for sair no nome do cliente ou da empresa
dele, o identificador deveria usar o domínio deles — e essa troca precisa acontecer
antes de criar o client no Google Cloud.

---

## 1. Dados que o Google Cloud vai pedir

| Campo | Valor |
|---|---|
| Nome do pacote (Android) | `com.devjefiro.financas` |
| SHA-1 de debug | `AA:AD:98:19:E2:D5:EE:A3:81:FE:3F:13:F6:FA:A6:72:53:CC:40:EB` |
| Redirect URI (Web) | `https://vbphqsolpbqsftiqyzze.supabase.co/auth/v1/callback` |

O SHA-1 acima é da `~/.android/debug.keystore` desta máquina. Serve só para builds de
debug. Quando houver keystore de release, é preciso adicionar o SHA-1 dela também —
senão o login quebra em produção.

A chave de release se cria com `tool/assinatura/criar_chave.ps1`, que mostra o SHA-1
no fim.

Para conferir ou obter de outra keystore:

```powershell
keytool -list -v -alias androiddebugkey -keystore "$env:USERPROFILE\.android\debug.keystore" -storepass android
```

---

## 2. Google Cloud Console

### 2.1 Projeto e tela de consentimento
1. Em <https://console.cloud.google.com>, crie um projeto (ou use um existente).
2. **APIs & Services → OAuth consent screen**: tipo **External**.
3. Preencha nome do app, e-mail de suporte e e-mail do desenvolvedor.
4. Escopos: os padrão (`email`, `profile`, `openid`) bastam.
5. **Test users**: enquanto a tela estiver em *Testing*, só as contas listadas aqui
   conseguem entrar. Adicione as contas do piloto, inclusive a sua.

### 2.2 OAuth client — Android
**APIs & Services → Credentials → Create Credentials → OAuth client ID**
- Application type: **Android**
- Package name: `com.devjefiro.financas`
- SHA-1: o valor da tabela acima

Esse client não aparece no código. Ele existe para o Google Play Services aceitar
emitir o token para o seu app. Não tem client secret.

### 2.3 OAuth client — Web application
Crie um segundo client:
- Application type: **Web application**
- Authorized redirect URIs: `https://vbphqsolpbqsftiqyzze.supabase.co/auth/v1/callback`

**Guarde o Client ID e o Client Secret deste.** São eles que você vai usar nos
passos 3 e 4.

### 2.4 OAuth client — iOS (só quando for publicar no iOS)
- Application type: **iOS**
- Bundle ID: `com.devjefiro.financas`
- Depois, o `REVERSED_CLIENT_ID` precisa entrar como URL scheme no `Info.plist`.

---

## 3. Supabase — provider Google

**Dashboard → Authentication → Providers → Google**
1. Ative o provider.
2. **Client ID**: o Client ID do **Web application** (passo 2.3).
3. **Client Secret**: o secret do mesmo client Web.
4. Em **Authorized Client IDs** (ou campo equivalente de client IDs adicionais),
   inclua também o Client ID do **Android** (passo 2.2).

O motivo: o token nativo vem com `aud` = Client ID Web (por causa do `serverClientId`),
mas o Supabase também valida a origem Android. Faltando qualquer um dos dois, o
`signInWithIdToken` responde com erro de audiência inválida.

---

## 4. `.env`

```
GOOGLE_SERVER_CLIENT_ID=<Client ID do Web application>
```

O `.env` é gitignored. O `.env.example` documenta a chave sem o valor.

---

## 5. Testar

```powershell
flutter run
```

Na tela de login, toque em **Continue with Google**. Entrando com uma conta que esteja
na lista de test users, o app deve criar a linha em `public.users` e seguir para o
onboarding.

### Se falhar

| Sintoma | Causa provável |
|---|---|
| `ApiException: 10` | SHA-1 ou package name não batem com o client Android |
| `No ID token from Google` | `serverClientId` vazio ou errado no `.env` |
| Erro de audiência / `invalid audience` | Client ID Web não cadastrado no provider do Supabase |
| `access_denied` | A conta não está em Test users |
| `GOOGLE_SERVER_CLIENT_ID ausente` | `.env` não preenchido |

---

## O que não fica resolvido por aqui

- **Usuário de teste por senha.** O usuário criado em `.test-user.env` entra por
  e-mail e senha, caminho que a interface não oferece. Ele continua servindo para
  testar a API e o RLS direto, mas não para entrar pelo app.
- **`RegisterScreen` e `ForgotPasswordScreen`** seguem como código órfão em
  `lib/view/auth/`, sem rota.
