import Foundation
import Observation

/// Descarga varios archivos de Eminus en paralelo y los reúne en un ZIP.
enum FileBundle {
    /// Un archivo y la carpeta del ZIP donde queda, si la hay.
    struct Entry: Hashable {
        var file: CampusFile
        var folder: String? = nil
    }

    struct Archive: Equatable {
        var url: URL
        var saved: Int
        var failed: [String]
        var failedEntries: [Entry] = []
        /// Carpeta con los archivos ya descargados: un reintento solo baja lo que falta.
        var staging: URL? = nil

        var total: Int { saved + failed.count }
        var isComplete: Bool { failed.isEmpty }
    }

    /// Pocas descargas a la vez: el resto de la app sigue consultando sin esperar.
    static let maxParallel = 4

    /// Nombre válido en Archivos y en otros sistemas al descomprimir.
    static func safeName(_ raw: String, fallback: String = "archivo") -> String {
        let banned = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters).union(.newlines)
        var name = String(String.UnicodeScalarView(raw.unicodeScalars.map { banned.contains($0) ? "-" : $0 }))
        name = name.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ".")))
        if name.count > 120 {
            let ext = (name as NSString).pathExtension
            name = ext.isEmpty || ext.count > 10 ? String(name.prefix(120))
                : String((name as NSString).deletingPathExtension.prefix(119 - ext.count)) + "." + ext
        }
        return name.isEmpty ? fallback : name
    }

    /// Rutas dentro del ZIP sin repetir: `Tarea.pdf`, `Tarea (2).pdf`. No distingue mayúsculas.
    static func paths(for entries: [Entry]) -> [String] {
        var used: Set<String> = []
        return entries.map { entry in
            let folder = entry.folder.map { safeName($0, fallback: "Carpeta") }
            let name = safeName(entry.file.name)
            func path(_ file: String) -> String { folder.map { $0 + "/" + file } ?? file }
            var candidate = path(name)
            var copy = 2
            while !used.insert(candidate.lowercased()).inserted {
                let ext = (name as NSString).pathExtension
                let base = (name as NSString).deletingPathExtension
                candidate = path(base + " (\(copy))" + (ext.isEmpty ? "" : "." + ext))
                copy += 1
            }
            return candidate
        }
    }

    /// Descarga cada archivo y crea `<título>.zip`. Un archivo que falla no detiene los demás.
    /// `reusing` conserva lo que ya bajó un intento anterior con el mismo título.
    static func archive(_ entries: [Entry], title: String, token: String, api: EminusAPI = EminusAPI(),
                        reusing previous: Archive? = nil,
                        progress: @escaping @MainActor (Int) -> Void) async throws -> Archive {
        guard !entries.isEmpty else { throw FileBundleError.empty }
        let manager = FileManager.default
        let staging: URL
        let fresh: Bool
        if let kept = previous?.staging, manager.fileExists(atPath: kept.path) {
            staging = kept
            fresh = false
        } else {
            staging = manager.temporaryDirectory.appendingPathComponent("zip-" + UUID().uuidString, isDirectory: true)
            fresh = true
        }
        let name = safeName(title, fallback: "Eminus")
        let folder = staging.appendingPathComponent(name, isDirectory: true)
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        var keep = false
        defer { if fresh && !keep { try? manager.removeItem(at: staging) } }

        let paths = paths(for: entries)
        var failed: [String] = []
        var failedEntries: [Entry] = []
        var saved = 0
        var newlySaved = 0
        var done = 0
        // Lo que ya está en la carpeta no se vuelve a descargar.
        let missing = entries.indices.filter { index in
            guard manager.fileExists(atPath: folder.appendingPathComponent(paths[index]).path) else { return true }
            saved += 1
            done += 1
            return false
        }
        if done > 0 { await progress(done) }
        try await withThrowingTaskGroup(of: (Int, URL?).self) { group in
            var pending = missing.makeIterator()
            func next() -> Bool {
                guard let index = pending.next() else { return false }
                let file = entries[index].file
                group.addTask(priority: .userInitiated) {
                    do { return (index, try await api.download(file, token: token)) }
                    catch is CancellationError { throw CancellationError() }
                    catch EminusError.signedOut { throw EminusError.signedOut }
                    catch { return (index, nil) }
                }
                return true
            }
            for _ in 0..<maxParallel { if !next() { break } }
            for try await (index, url) in group {
                if let url {
                    let target = folder.appendingPathComponent(paths[index])
                    do {
                        try manager.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                        try manager.moveItem(at: url, to: target)
                        saved += 1
                        newlySaved += 1
                    } catch {
                        failed.append(entries[index].file.name)
                        failedEntries.append(entries[index])
                    }
                    try? manager.removeItem(at: url.deletingLastPathComponent())
                } else {
                    failed.append(entries[index].file.name)
                    failedEntries.append(entries[index])
                }
                done += 1
                await progress(done)
                _ = next()
            }
        }
        try Task.checkCancellation()
        guard saved > 0 else { throw FileBundleError.nothingSaved }
        // Un reintento que no consiguió ningún archivo nuevo es un fallo: se conserva el ZIP anterior.
        if previous != nil, !missing.isEmpty, newlySaved == 0 { throw FileBundleError.nothingSaved }
        let url = try await zip(folder, named: name)
        // La carpeta se entrega con el resultado; `ZipJob` la borra si el ZIP quedó completo y sigue vigente.
        keep = true
        return Archive(url: url, saved: saved, failed: failed, failedEntries: failedEntries, staging: staging)
    }

    /// iOS comprime una carpeta al leerla con `.forUploading`. Se hace fuera del hilo principal.
    static func zip(_ folder: URL, named name: String) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let manager = FileManager.default
                let output = manager.temporaryDirectory.appendingPathComponent("archive-" + UUID().uuidString, isDirectory: true)
                let destination = output.appendingPathComponent(name + ".zip")
                var coordination: NSError?
                var failure: Error?
                do { try manager.createDirectory(at: output, withIntermediateDirectories: true) }
                catch { continuation.resume(throwing: error); return }
                NSFileCoordinator().coordinate(readingItemAt: folder, options: .forUploading, error: &coordination) { zipped in
                    do { try manager.copyItem(at: zipped, to: destination) } catch { failure = error }
                }
                if let error = coordination ?? failure { continuation.resume(throwing: error) }
                else { continuation.resume(returning: destination) }
            }
        }
    }

    /// Archivos de todas las unidades de un curso, cada una en su carpeta.
    static func courseContent(course: String, units: [CampusResource], token: String, api: EminusAPI = EminusAPI()) async throws -> [Entry] {
        let units = [CampusResource(id: "0", title: "Inicio")] + units.filter { $0.id != "0" }
        var entries: [Entry] = []
        var seen: Set<String> = []
        for unit in units {
            let elements: [CampusResource]
            do { elements = try await api.elements(course: course, unit: unit.id, token: token) }
            catch EminusError.signedOut { throw EminusError.signedOut }
            catch is CancellationError { throw CancellationError() }
            catch { continue }
            // El listado no siempre trae los archivos; el detalle sí.
            let detailed = try await withThrowingTaskGroup(of: (Int, [CampusFile]).self) { group in
                var pending = elements.enumerated().makeIterator()
                func next() -> Bool {
                    guard let pair = pending.next() else { return false }
                    let (index, element) = pair
                    group.addTask(priority: .userInitiated) {
                        guard EminusAPI.identifier(element.id) != nil else { return (index, element.files) }
                        do { return (index, element.files + (try await api.element(course: course, id: element.id, token: token)).files) }
                        catch EminusError.signedOut { throw EminusError.signedOut }
                        catch is CancellationError { throw CancellationError() }
                        catch { return (index, element.files) }
                    }
                    return true
                }
                for _ in 0..<maxParallel { if !next() { break } }
                var files = Array(repeating: [CampusFile](), count: elements.count)
                for try await (index, found) in group { files[index] = found; _ = next() }
                return files.flatMap { $0 }
            }
            let folder = EminusText.plain(unit.title)
            for file in detailed where seen.insert(file.id).inserted {
                entries.append(Entry(file: file, folder: folder))
            }
        }
        return entries
    }
}

enum FileBundleError: LocalizedError {
    case empty, nothingSaved
    var errorDescription: String? {
        switch self {
        case .empty: return "No hay archivos para descargar."
        case .nothingSaved: return "No se pudo descargar ningún archivo."
        }
    }
}

/// Estado de un ZIP en curso, compartido por la lista de archivos y el contenido del curso.
@MainActor
@Observable
final class ZipJob {
    enum Phase: Equatable {
        case idle, collecting
        case downloading(done: Int, total: Int)
        case finished(FileBundle.Archive)
        case failed(String)
    }

    private(set) var phase: Phase = .idle
    /// El último ZIP recién creado. Las vistas abren Quick Look y vibran solo cuando cambia,
    /// no cuando se vuelve a mostrar uno anterior.
    private(set) var created: FileBundle.Archive?
    /// Error de un reintento que no reemplazó el ZIP anterior.
    private(set) var lastError: String?
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Intento cancelado que aún puede estar escribiendo: el siguiente lo espera antes de empezar.
    @ObservationIgnored private var finishing: Task<Void, Never>?
    @ObservationIgnored private var attempt = UUID()
    @ObservationIgnored private var retrying: FileBundle.Archive?
    @ObservationIgnored private var lastTitle = "Archivos de Eminus"
    /// Todo lo que pidió la persona: reintentar vuelve a armar el ZIP completo, no solo los faltantes.
    @ObservationIgnored private var lastEntries: [FileBundle.Entry] = []

    var isRunning: Bool {
        switch phase {
        case .collecting, .downloading: return true
        default: return false
        }
    }

    var archive: FileBundle.Archive? {
        if case let .finished(archive) = phase { return archive }
        return nil
    }

    /// `collect` reúne la lista; una lista fija se pasa como `{ _ in entries }`.
    func start(title: String, token: String?, collect: @escaping (String) async throws -> [FileBundle.Entry]) {
        run(title: title, token: token, reusing: nil, collect: collect)
    }

    /// Vuelve a armar el ZIP completo; solo descarga lo que faltó. Si falla, se conserva el anterior.
    func retryFailed(token: String?) {
        guard let archive, !archive.failedEntries.isEmpty else { return }
        let entries = lastEntries.isEmpty ? archive.failedEntries : lastEntries
        run(title: lastTitle, token: token, reusing: archive) { _ in entries }
    }

    func cancel() {
        attempt = UUID()
        task?.cancel()
        finishing = task
        task = nil
        // Cancelar un reintento deja el ZIP anterior; cancelar uno nuevo vuelve al inicio.
        phase = retrying.map { .finished($0) } ?? .idle
        retrying = nil
    }

    private func run(title: String, token: String?, reusing previous: FileBundle.Archive?,
                     collect: @escaping (String) async throws -> [FileBundle.Entry]) {
        guard !isRunning else { return }
        guard let token else {
            // Sin sesión, un reintento conserva el ZIP que ya había.
            if let previous { lastError = EminusError.signedOut.localizedDescription; phase = .finished(previous) }
            else { phase = .failed(EminusError.signedOut.localizedDescription) }
            return
        }
        let waitFor = finishing
        finishing = nil
        let id = UUID()
        attempt = id
        retrying = previous
        lastError = nil
        let replaced = archive
        lastTitle = title
        phase = .collecting
        task = Task(priority: .userInitiated) { [weak self] in
            await waitFor?.value
            do {
                let entries = try await collect(token)
                guard !entries.isEmpty else { throw FileBundleError.empty }
                guard self?.attempt == id else { return }
                self?.lastEntries = entries
                self?.phase = .downloading(done: 0, total: entries.count)
                let archive = try await FileBundle.archive(entries, title: title, token: token, reusing: previous) { done in
                    guard self?.attempt == id else { return }
                    self?.phase = .downloading(done: done, total: entries.count)
                }
                // Un intento cancelado o reemplazado no publica su resultado ni borra la carpeta reutilizable.
                guard let self, self.attempt == id else {
                    if let staging = archive.staging, staging != previous?.staging { try? FileManager.default.removeItem(at: staging) }
                    return
                }
                var result = archive
                // La copia sin comprimir solo se guarda si queda algo por reintentar.
                if result.isComplete, let staging = result.staging {
                    try? FileManager.default.removeItem(at: staging)
                    result.staging = nil
                }
                if let replaced {
                    if replaced.url != result.url { try? FileManager.default.removeItem(at: replaced.url.deletingLastPathComponent()) }
                    if let old = replaced.staging, old != result.staging { try? FileManager.default.removeItem(at: old) }
                }
                self.retrying = nil
                self.created = result
                self.phase = .finished(result)
            } catch {
                guard let self, self.attempt == id else { return }
                self.retrying = nil
                if error is CancellationError {
                    self.phase = previous.map { .finished($0) } ?? .idle
                } else if let previous {
                    self.lastError = error.localizedDescription
                    self.phase = .finished(previous)
                } else {
                    self.phase = .failed(error.localizedDescription)
                }
            }
        }
    }
}
