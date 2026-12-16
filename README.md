# QCY Control — protótipo iOS

Projeto independente para MeloBuds N65, iOS 18+. Transparência validada manualmente pelo usuário; ANC e Normal ainda precisam de teste. O app usa CoreBluetooth, e os controles e atalhos abrem o app para realizar a operação. Não há garantia de operação em segundo plano ou com tela bloqueada. Escrita sem resposta confirma apenas envio local, não mudança efetiva do fone.

## Compilar
Suba os arquivos e pastas preservando a estrutura, inclusive `.github/workflows/build-ios.yml`. GitHub Actions compila sem assinatura. Também pode gerar o projeto no macOS com `brew install xcodegen` e `xcodegen generate`.

## Instalar
O artefato não é instalável diretamente. É necessário assinar com uma conta Apple e provisionamento compatível. Não coloque senhas ou certificados no repositório. Conta gratuita no Xcode tem prazo de 7 dias; instalação exclusiva pelo iPhone não está resolvida. Código não compilado ou testado neste ambiente.
