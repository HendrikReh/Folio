import FolioCatalog
import FolioCore
import Foundation
import GRDB

/// People: the sidebar's list, naming the faces of the photo in the loupe, and the
/// sheet of faces that might show a person.
extension AppModel {
    func observePeople() {
        guard let catalog else { return }
        peopleTask?.cancel()
        peopleTask = Task { [weak self] in
            let observation = ValueObservation.tracking(PersonSummary.fetchAll).removeDuplicates()
            do {
                for try await people in observation.values(in: catalog.dbPool) {
                    self?.peopleDidChange(people)
                }
            } catch {
                self?.errorMessage = error.localizedDescription
            }
        }
    }

    private func peopleDidChange(_ newPeople: [PersonSummary]) {
        people = newPeople
        let known = Set(newPeople.map(\.id))
        if case .person(let id) = selection, !known.contains(id) { selection = .all }
        if let id = filter.personId, !known.contains(id) { filter.personId = nil }
        loadFocusedFaces()
    }

    var selectedPerson: PersonSummary? {
        guard case .person(let id) = selection else { return nil }
        return people.first { $0.id == id }
    }

    // MARK: The faces in the loupe

    /// Reads the faces of the focused photo and the guesses for those without a name.
    func loadFocusedFaces() {
        facesTask?.cancel()
        guard let catalog, let id = focusedID else {
            focusedFaces = []
            faceGuesses = [:]
            return
        }
        if focusedFaces.first?.assetId != id {
            focusedFaces = []
            faceGuesses = [:]
        }
        facesTask = Task { [weak self] in
            let found = try? await catalog.dbPool.read { db in
                let faces = try FaceInfo.fetch(db, assetId: id)
                var guesses: [Int64: FaceSuggestion] = [:]
                for face in faces where face.personId == nil {
                    guesses[face.id] = try People.guess(db, faceId: face.id)
                }
                return (faces, guesses)
            }
            guard !Task.isCancelled, let self, let found, self.focusedID == id else { return }
            self.focusedFaces = found.0
            self.faceGuesses = found.1
        }
    }

    /// Names a face as typed: an existing person, or a new one.
    func nameFace(_ faceId: Int64, as name: String) {
        changeFaces { db in try People.name(db, faceId: faceId, as: name) }
    }

    func nameFace(_ faceId: Int64, personId: Int64) {
        changeFaces { db in try People.name(db, faceIds: [faceId], personId: personId) }
    }

    func unnameFace(_ faceId: Int64) {
        changeFaces { db in try People.unname(db, faceId: faceId) }
    }

    /// "This is not that person."
    func rejectFace(_ faceId: Int64, personId: Int64) {
        changeFaces { db in try People.reject(db, faceIds: [faceId], personId: personId) }
    }

    /// People whose name contains what is typed, for the naming popover.
    func people(matching typed: String) -> [PersonSummary] {
        let text = Keyword.clean(typed)
        guard !text.isEmpty else { return Array(people.sorted { $0.photoCount > $1.photoCount }.prefix(8)) }
        return Array(people.filter { $0.name.localizedCaseInsensitiveContains(text) }.prefix(8))
    }

    private func changeFaces(_ change: @escaping @Sendable (Database) throws -> Void) {
        guard let catalog else { return }
        Task { [weak self] in
            do {
                try await catalog.dbPool.write { db in try change(db) }
                self?.loadFocusedFaces()
                self?.loadSuggestions()
            } catch {
                self?.reportFailedWrite(error)
            }
        }
    }

    // MARK: People in the sidebar

    func promptToRename(_ person: PersonSummary) {
        nameDraft = person.name
        namePrompt = .renamePerson(person.id)
    }

    func renamePerson(_ id: Int64, to name: String) {
        guard let catalog else { return }
        let wasSelected = selection == .person(id)
        Task { [weak self] in
            do {
                let remaining = try await catalog.dbPool.write { db in try People.rename(db, personId: id, to: name) }
                // Merged with another person: follow the photos there.
                if remaining != id, wasSelected { self?.selection = .person(remaining) }
                self?.loadFocusedFaces()
            } catch {
                self?.reportFailedWrite(error)
            }
        }
    }

    func deletePerson(_ id: Int64) {
        changeFaces { db in try People.delete(db, personId: id) }
    }

    // MARK: Suggestions

    /// Opens the sheet of faces without a name that look most like the person.
    func showSuggestions(for person: PersonSummary) {
        suggestions = []
        suggestionsPerson = person
        loadSuggestions()
    }

    func loadSuggestions() {
        guard let catalog, let person = suggestionsPerson else { return }
        Task { [weak self] in
            let found = (try? await catalog.dbPool.read { db in try People.suggestions(db, for: person.id, limit: 48) }) ?? []
            guard let self, self.suggestionsPerson?.id == person.id else { return }
            self.suggestions = found
        }
    }

    /// Says for faces of the sheet whether they show its person.
    func answerSuggestions(_ faceIds: [Int64], show: Bool) {
        guard let person = suggestionsPerson, !faceIds.isEmpty else { return }
        changeFaces { db in
            if show {
                try People.name(db, faceIds: faceIds, personId: person.id)
            } else {
                try People.reject(db, faceIds: faceIds, personId: person.id)
            }
        }
    }
}
