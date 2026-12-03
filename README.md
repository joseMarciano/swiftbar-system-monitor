# System Monitor para SwiftBar

Mostra CPU e RAM do Mac na barra de menus. Ao clicar, exibe os cinco processos
com maior uso de CPU e os cinco com maior memória residente. Inclui processos
em segundo plano.

## Instalação

Requer macOS 12 ou posterior e [SwiftBar](https://swiftbar.app/) instalado.
No SwiftBar, escolha uma **Plugin Folder**. Copie
`system-monitor.10s.sh` para essa pasta e torne-o executável:

```bash
cp system-monitor.10s.sh "/caminho/da/sua/Plugin Folder/"
chmod +x "/caminho/da/sua/Plugin Folder/system-monitor.10s.sh"
```

O SwiftBar atualizará o indicador a cada 10 segundos. O padrão é mostrar
CPU e RAM em porcentagem. No menu, escolha **RAM usada/total** para mostrar
GiB, ou **RAM em %** para voltar. A escolha fica somente neste Mac, em
`~/Library/Application Support/swiftbar-system-monitor/memory-mode`.

## Métricas

A CPU geral é a fração não ociosa informada por `top`. A RAM usada também
vem de `top`; o total físico vem de `sysctl`. Cada processo vem de `ps`:
CPU pode ultrapassar 100% quando usa vários núcleos; memória é RSS (memória
residente), que não soma diretamente à RAM usada pelo sistema. Não há
agrupamento por aplicativo, histórico, rede ou necessidade de privilégios
elevados. Leituras indisponíveis aparecem como `--`, sem valor em cache.

## Testes e remoção

```bash
bash test/plugin.sh
```

Para remover, apague `system-monitor.10s.sh` da Plugin Folder escolhida.
Se também quiser apagar a preferência, remova apenas a pasta
`~/Library/Application Support/swiftbar-system-monitor/`.
