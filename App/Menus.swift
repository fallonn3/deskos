import SwiftUI

extension Mesa {
    func alternaMenu(_ id: String) {
        if menu?.id == id { menu = nil; return }
        let x = alvos[id]?.quadro.minX ?? 0
        let itens = itensDoMenu(id)
        guard !itens.isEmpty else { return }
        withAnimation(.easeOut(duration: 0.12)) { menu = MenuAberto(id: id, origem: CGPoint(x: x, y: Metrica.barra + 2), itens: itens) }
        Haptica.selecao()
    }

    func menuDeContexto(em p: CGPoint) {
        let proximo = Fundo.todos[(fundo + 1) % Fundo.todos.count].nome
        let itens: [ItemMenu] = [
            ItemMenu(titulo: "Papel de parede: \(proximo)", acao: { Mesa.shared.trocaFundo() }),
            ItemMenu(titulo: "Organizar janelas", acao: { Mesa.shared.organiza() }),
            ItemMenu(titulo: "Buscar…", atalho: "⌘K", acao: { Mesa.shared.alternaBusca() }),
            .linha,
            ItemMenu(titulo: "Instalar apps…", acao: { Mesa.shared.abre(.loja) }),
            ItemMenu(titulo: "Ajustes…", atalho: "⌘,", acao: { Mesa.shared.abre(.ajustes) }),
        ]
        withAnimation(.easeOut(duration: 0.12)) { menu = MenuAberto(id: "contexto", origem: p, itens: itens) }
        Haptica.selecao()
    }

    func executa(_ item: ItemMenu) {
        guard item.ativo else { return }
        withAnimation(.easeOut(duration: 0.1)) { menu = nil }
        item.acao()
    }

    func trocaFundo() {
        withAnimation(.easeInOut(duration: 0.5)) { fundo = (fundo + 1) % Fundo.todos.count }
    }

    func itensDoMenu(_ id: String) -> [ItemMenu] {
        let m = Mesa.shared
        let j = frente
        switch id {
        case "barra-logo":
            return [
                ItemMenu(titulo: "Sobre o DeskOS", acao: { m.abre(.ajustes) }),
                .linha,
                ItemMenu(titulo: "Voltar ao Início", ativo: m.modo == .toque, acao: { m.voltaAoInicio() }),
                ItemMenu(titulo: "Ajustes…", atalho: "⌘,", acao: { m.abre(.ajustes) }),
                ItemMenu(titulo: "Buscar…", atalho: "⌘K", acao: { m.alternaBusca() }),
                .linha,
                ItemMenu(titulo: "Organizar janelas", ativo: !janelas.isEmpty, acao: { m.organiza() }),
                ItemMenu(titulo: "Minimizar tudo", ativo: !janelas.isEmpty, acao: { m.minimizaTudo() }),
                ItemMenu(titulo: "Fechar tudo", ativo: !janelas.isEmpty, acao: { m.fechaTudo() }),
            ]
        case "barra-app":
            guard let j else {
                return [ItemMenu(titulo: "Ajustes…", atalho: "⌘,", acao: { m.abre(.ajustes) })]
            }
            return [
                ItemMenu(titulo: "Sobre \(j.nome)", acao: { m.avisa(j.nome, j.appWeb.map { "App da web: \($0.detalhe)." } ?? "Parte do DeskOS 1.0.", simbolo: j.app.simbolo) }),
                .linha,
                ItemMenu(titulo: "Esconder \(j.nome)", atalho: "⌘M", acao: { m.minimiza(j) }),
                ItemMenu(titulo: "Encerrar \(j.nome)", atalho: "⌘Q", acao: { m.fechaApp(j) }),
            ]
        case "barra-arquivo":
            switch j?.app {
            case .navegador?:
                return [
                    ItemMenu(titulo: "Nova aba", atalho: "⌘T", acao: { m.novaAba() }),
                    ItemMenu(titulo: "Nova janela", atalho: "⌘N", acao: { m.novaJanela(.navegador) }),
                    ItemMenu(titulo: "Abrir endereço", atalho: "⌘L", acao: { if let j { m.focaEndereco(j) } }),
                    .linha,
                    ItemMenu(titulo: "Recarregar página", atalho: "⌘R", acao: { j?.navegador?.atual.web.reload() }),
                    ItemMenu(titulo: "Fechar aba", atalho: "⌘W", acao: { m.fechaAbaOuJanela() }),
                ]
            case .notas?:
                return [
                    ItemMenu(titulo: "Nova nota", atalho: "⌘N", acao: { if let j { m.novaNota(em: j); m.foco = .nota(j.id) } }),
                    ItemMenu(titulo: "Apagar nota", ativo: j?.notaAtual != nil, acao: {
                        if let j, let n = j.notaAtual { m.notas.apaga(n); j.notaAtual = m.notas.lista.first?.id }
                    }),
                    .linha,
                    ItemMenu(titulo: "Fechar janela", atalho: "⌘W", acao: { if let j { m.fecha(j) } }),
                ]
            case .arquivos?:
                return [
                    ItemMenu(titulo: "Nova janela", atalho: "⌘N", acao: { m.novaJanela(.arquivos) }),
                    ItemMenu(titulo: "Importar do iPhone…", acao: { m.importar() }),
                    .linha,
                    ItemMenu(titulo: "Fechar janela", atalho: "⌘W", acao: { if let j { m.fecha(j) } }),
                ]
            default:
                return [
                    ItemMenu(titulo: "Nova janela do Navegador", atalho: "⌘N", acao: { m.novaJanela(.navegador) }),
                    ItemMenu(titulo: "Importar do iPhone…", acao: { m.importar() }),
                    .linha,
                    ItemMenu(titulo: "Fechar janela", atalho: "⌘W", ativo: j != nil, acao: { if let j { m.fecha(j) } }),
                ]
            }
        case "barra-janela":
            var itens: [ItemMenu] = [
                ItemMenu(titulo: "Minimizar", atalho: "⌘M", ativo: j != nil, acao: { if let j { m.minimiza(j) } }),
                ItemMenu(titulo: "Zoom", ativo: j != nil, acao: { if let j { m.zoom(j) } }),
                ItemMenu(titulo: "Tela cheia", atalho: "⌃⌘F", ativo: j != nil && j?.app.tamanhoFixo == nil, acao: { if let j { m.alternaTelaCheia(j) } }),
                ItemMenu(titulo: "Organizar janelas", ativo: !janelas.isEmpty, acao: { m.organiza() }),
                ItemMenu(titulo: "Próxima janela", atalho: "⌘`", ativo: janelas.count > 1, acao: { m.proximaJanela() }),
            ]
            if !janelas.isEmpty {
                itens.append(.linha)
                for w in janelas.reversed() {
                    itens.append(ItemMenu(titulo: titulo(de: w), marcado: w === j, acao: { m.mostra(w) }))
                }
            }
            return itens
        case "barra-ajuda":
            return [
                ItemMenu(titulo: "Como ligar num monitor", acao: {
                    m.avisa("Ligar num monitor", Aparelho.caboFunciona ? "Adaptador HDMI ou AirPlay: Central de Controle, Espelhar Tela." : "AirPlay: Central de Controle, Espelhar Tela. Este iPhone não passa vídeo pelo cabo.", simbolo: "display")
                }),
                ItemMenu(titulo: "Atalhos de teclado", acao: {
                    m.avisa("Atalhos", "⌘T aba · ⌘L endereço · ⌘K busca · ⌘W fecha · ⌘M minimiza", simbolo: "keyboard")
                }),
                ItemMenu(titulo: "Guia rápido (PDF)", acao: {
                    m.abreArquivo(Arquivos.pasta(.documentos).appendingPathComponent("Guia rápido do DeskOS.pdf"))
                }),
            ]
        default:
            return []
        }
    }

    func titulo(de j: Janela) -> String {
        if let a = j.appWeb { return a.nome }
        if let n = j.navegador { return n.atual.inicio ? "Navegador" : n.atual.titulo }
        if j.app == .notas { return notas.nota(j.notaAtual)?.titulo ?? "Notas" }
        if let e = j.explorador { return e.titulo }
        return j.app.nome
    }
}
