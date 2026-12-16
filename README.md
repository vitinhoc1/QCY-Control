# QCY Control 2.0 para iOS 18+

Controle Transparência, ANC e Normal no QCY MeloBuds N65 pelo app, Central de Controle, Atalhos ou Siri.

## Primeira conexão

Conecte o N65 no iPhone. Abra o app uma vez, autorize o Bluetooth e envie um comando. Adicione os três controles à Central de Controle. Os intents não solicitam a abertura da interface, inclusive em caso de erro. O iOS pode exigir autenticação ou limitar a execução com a tela bloqueada, após encerramento forçado ou por falta de tempo em segundo plano.

- O app usa bluetooth-central e recupera conexões restauradas pelo iOS sem repetir comandos. Cada processo mantém sua própria conexão e guarda o UUID localmente. Não é necessário configurar App Groups para assinar com SideStore.
- A partir do SDK e iOS 26, os intents declaram o modo de segundo plano. Com Xcode 27 e iOS 27 ou posterior, solicitam exclusivamente o processo principal. Em versões anteriores o sistema pode executar o intent na extensão, que não dispõe do modo de segundo plano do app nem de restauração.
- A sequência de conexão prioriza a sessão atual, periféricos conectados ao sistema e o UUID salvo. A busca em segundo plano exige anúncio de A002. Se o fone anunciar apenas o nome N65-APP e não houver UUID disponível no processo, reconecte pelo app e tente novamente. A extensão pode precisar encontrar o fone já conectado pelo sistema.
- A escrita em A002/0001 aguarda a resposta GATT quando suportada. Se o fone só aceitar escrita sem resposta, o intent aguarda a disponibilidade da fila e conclui após a entrega ao CoreBluetooth. Nenhum desses resultados comprova o modo acústico. Notificações sem protocolo de confirmação validado servem apenas para diagnóstico.

## Compilar e instalar

O GitHub Actions gera o artefato QCYControl-IPA em cada envio à main ou execução manual. Extraia QCYControl.ipa do ZIP e assine pelo SideStore com provisionamento para o app e a extensão. O IPA não vem assinado. No Mac, instale XcodeGen e execute `xcodegen generate`. Use Xcode 26 ou posterior para incluir supportedModes e Xcode 27 ou posterior para allowedExecutionTargets.

## Validação no iPhone

1. Confira os três modos no app e, com o app em segundo plano, repita cada modo pela Central, Siri e Atalhos. Verifique o áudio e se a interface permaneceu fechada.
2. Repita com tela bloqueada, depois de desconectar e reconectar o N65 e após vários acionamentos. Com o Bluetooth desligado, confirme o erro sem abrir o app.
3. No Console do macOS, filtre pelo subsistema com.vitinhoc1.qcycontrol e categoria BLE. Confira o processo, restauração, desconexões, confirmações e notificações. Teste a restauração após encerramento pelo sistema, sem forçar o fechamento manual.

## Referências da Apple

[Modos de execução](https://developer.apple.com/documentation/appintents/appintent/supportedmodes) · [Processos permitidos](https://developer.apple.com/documentation/appintents/appintent/allowedexecutiontargets) · [WidgetKit](https://developer.apple.com/documentation/widgetkit/adding-interactivity-to-widgets-and-live-activities) · [Busca em segundo plano](https://developer.apple.com/documentation/corebluetooth/cbcentralmanager/scanforperipherals%28withservices:options:%29) · [Restauração](https://developer.apple.com/documentation/corebluetooth/cbcentralmanagerdelegate/centralmanager%28_:willrestorestate:%29) · [Escrita GATT](https://developer.apple.com/documentation/corebluetooth/cbperipheral/writevalue%28_:for:type:%29)

## Interface 2.0

A barra inferior dá acesso a Início, Áudio, Gestos e Ajustes. O tema segue o iPhone ou a escolha em Ajustes. O botão de diagnóstico mostra a sessão BLE de controle e o último envio desta tela. O destaque do modo representa o pedido local, sem inferir o estado acústico.

- A consulta manual de bateria e firmware é independente do envio dos comandos. Lê somente os serviços Bluetooth SIG 180F e 180A do dispositivo conectado. Para separar as peças, exige identificação explícita no descritor 2901 do nível 2A19. Um traço significa ausência de leitura válida. O raio depende do estado de carga 2A1A. Não há garantia de que o N65 exponha esses serviços. Os dados são descartados ao sair da sessão.
- O equalizador de cinco bandas processa arquivos locais mono ou estéreo a partir de 32 kHz pelo AVAudioUnitEQ. Os perfis permanecem no iPhone. A reprodução para ao entrar em segundo plano. O DSP interno do fone e o áudio de outros apps não são modificados.
- Em Gestos, cada imagem funciona como atalho de toque configurável para um dos três comandos reais. O mapeamento não altera os sensores físicos.
- Sem protocolo validado para intensidade, áudio espacial, modo gamer, multiponto, localização, teste de encaixe e movimentos da cabeça, o app informa os limites e não envia pacotes experimentais.
