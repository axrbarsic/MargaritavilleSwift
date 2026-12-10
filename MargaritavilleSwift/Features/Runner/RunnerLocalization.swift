import Foundation

enum RunnerLanguage: String, CaseIterable, Codable, Identifiable, Sendable {
    case ru, en, uk, es, ht, jam

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .ru: "Русский"
        case .en: "English"
        case .uk: "Українська"
        case .es: "Español"
        case .ht: "Kreyòl ayisyen"
        case .jam: "Patwa (Jamaica)"
        }
    }

    var locale: Locale {
        switch self {
        case .ru: Locale(identifier: "ru")
        case .en, .jam: Locale(identifier: "en")
        case .uk: Locale(identifier: "uk")
        case .es: Locale(identifier: "es")
        case .ht: Locale(identifier: "fr")
        }
    }

    var customShortMonths: [String]? {
        switch self {
        case .ht: ["janv.", "fev.", "mas", "avr.", "me", "jen", "jiyè", "out", "sept.", "okt.", "nov.", "des."]
        case .jam: ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        case .ru, .en, .uk, .es: nil
        }
    }
}

struct RunnerStrings: Sendable {
    let language: RunnerLanguage
    private var p: Pack { Pack.forLanguage(language) }

    var mode: String { p.mode }
    var menu: String { p.menu }
    var emptyTitle: String { p.emptyTitle }
    var emptyHint: String { p.emptyHint }
    var pickCleaners: String { p.pickCleaners }
    var team: String { p.team }
    var alphabet: String { p.alphabet }
    var newList: String { p.newList }
    var hint: String { p.hint }
    var pickTitleNew: String { p.pickTitleNew }
    var pickTitleTeam: String { p.pickTitleTeam }
    var pickNoteNew: String { p.pickNoteNew }
    var pickNoteTeam: String { p.pickNoteTeam }
    var pickNone: String { p.pickNone }
    var cancel: String { p.cancel }
    var rowReady: String { p.rowReady }
    var rowTodo: String { p.rowTodo }
    var settings: String { p.settings }
    var close: String { p.close }
    var languageLabel: String { p.languageLabel }
    var sound: String { p.sound }
    var testHaptics: String { p.testHaptics }
    var haptics: String { p.haptics }
    var rain: String { "Matrix Rain" }
    var depth: String { p.depth }
    var hdrGlow: String { p.hdrGlow }
    var vividPalette: String { p.vividPalette }
    var directory: String { p.directory }
    var addEmployee: String { p.addEmployee }
    var namePlaceholder: String { p.namePlaceholder }
    var add: String { p.add }
    var save: String { p.save }
    var edit: String { p.edit }
    var remove: String { p.remove }
    var removeNote: String { p.removeNote }
    var nameRequired: String { p.nameRequired }
    var storageWarning: String { p.storageWarning }

    func counterLabel(done: Int, total: Int) -> String {
        p.counterLabel.replacingOccurrences(of: "{done}", with: "\(done)").replacingOccurrences(of: "{total}", with: "\(total)")
    }

    func pickDone(_ count: Int) -> String {
        p.pickDone.replacingOccurrences(of: "{n}", with: "\(count)")
    }

    func dragHandle(name: String) -> String {
        p.dragHandle.replacingOccurrences(of: "{name}", with: name)
    }

    func removeConfirm(name: String) -> String {
        p.removeConfirm.replacingOccurrences(of: "{name}", with: name)
    }

    func formatDate(_ date: Date) -> String {
        if let months = language.customShortMonths {
            let calendar = Calendar.current
            let day = calendar.component(.day, from: date)
            let monthIndex = calendar.component(.month, from: date) - 1
            if months.indices.contains(monthIndex) {
                return "\(day) \(months[monthIndex])"
            }
        }
        let formatter = DateFormatter()
        formatter.locale = language.locale
        formatter.setLocalizedDateFormatFromTemplate("dMMM")
        return formatter.string(from: date)
    }

    private struct Pack: Sendable {
        let mode, menu, counterLabel, emptyTitle, emptyHint, pickCleaners: String
        let team, alphabet, newList, hint, pickTitleNew, pickTitleTeam: String
        let pickNoteNew, pickNoteTeam, pickNone, pickDone, cancel: String
        let rowReady, rowTodo, dragHandle, settings, close, languageLabel: String
        let sound, testHaptics, haptics, depth, hdrGlow, vividPalette, directory, addEmployee: String
        let namePlaceholder, add, save, edit, remove, removeConfirm: String
        let removeNote, nameRequired, storageWarning: String

        static func forLanguage(_ lang: RunnerLanguage) -> Pack {
            switch lang {
            case .ru:
                Pack(
                    mode: "Режим", menu: "Меню", counterLabel: "Готово {done} из {total}",
                    emptyTitle: "Список на завтра пуст", emptyHint: "Выбери уборщиц, которые работают завтра, и подготовь им тележки.",
                    pickCleaners: "Выбрать уборщиц", team: "Состав", alphabet: "По алфавиту", newList: "Новый список",
                    hint: "Удержи имя, чтобы отметить готовность, удержи снова, чтобы вернуть жёлтый. Для перестановки используй ≡. Нижние кнопки тоже срабатывают по удержанию.",
                    pickTitleNew: "Кто работает завтра?", pickTitleTeam: "Состав списка",
                    pickNoteNew: "Отметь сотрудников, которые работают завтра.", pickNoteTeam: "Отметки готовности оставшихся сохранятся.",
                    pickNone: "Выбери хотя бы одну", pickDone: "Готово · {n}", cancel: "Отмена",
                    rowReady: "готова", rowTodo: "нужно подготовить", dragHandle: "Переставить {name}",
                    settings: "Настройки", close: "Закрыть", languageLabel: "Язык", sound: "Звук",
                    testHaptics: "Проверить", haptics: "Тактильный отклик", depth: "Живые 3D-ячейки", hdrGlow: "HDR-свечение", vividPalette: "Сочная палитра",
                    directory: "Справочник", addEmployee: "Добавить сотрудника", namePlaceholder: "Имя",
                    add: "Добавить", save: "Сохранить", edit: "Изменить", remove: "Удалить",
                    removeConfirm: "Удалить {name} из справочника?", removeNote: "Если сотрудник есть в текущем листе, его строка скроется.",
                    nameRequired: "Введи имя", storageWarning: "Не удаётся сохранять на устройстве. Изменения пропадут после закрытия приложения."
                )
            case .en:
                Pack(
                    mode: "Mode", menu: "Menu", counterLabel: "{done} of {total} ready",
                    emptyTitle: "Tomorrow's list is empty", emptyHint: "Pick the housekeepers working tomorrow and get their carts ready.",
                    pickCleaners: "Pick housekeepers", team: "Team", alphabet: "A to Z", newList: "New list",
                    hint: "Hold a name to mark the cart ready, hold again to make it yellow. Use ≡ to reorder. Bottom buttons also work by holding.",
                    pickTitleNew: "Who works tomorrow?", pickTitleTeam: "List team",
                    pickNoteNew: "Select the staff working tomorrow.", pickNoteTeam: "Ready marks of the remaining staff are kept.",
                    pickNone: "Pick at least one", pickDone: "Done · {n}", cancel: "Cancel",
                    rowReady: "ready", rowTodo: "needs preparing", dragHandle: "Move {name}",
                    settings: "Settings", close: "Close", languageLabel: "Language", sound: "Sound",
                    testHaptics: "Test", haptics: "Haptic feedback", depth: "Live 3D cells", hdrGlow: "HDR glow", vividPalette: "Vivid palette",
                    directory: "Staff directory", addEmployee: "Add staff member", namePlaceholder: "Name",
                    add: "Add", save: "Save", edit: "Edit", remove: "Delete",
                    removeConfirm: "Delete {name} from the directory?", removeNote: "If this person is on the current list, the row will be hidden.",
                    nameRequired: "Enter a name", storageWarning: "Cannot save on this device. Changes will be lost when the app closes."
                )
            case .uk:
                Pack(
                    mode: "Режим", menu: "Меню", counterLabel: "Готово {done} з {total}",
                    emptyTitle: "Список на завтра порожній", emptyHint: "Обери прибиральниць, які працюють завтра, і підготуй їм візки.",
                    pickCleaners: "Обрати прибиральниць", team: "Склад", alphabet: "За абеткою", newList: "Новий список",
                    hint: "Утримуй ім'я, щоб позначити готовність, утримуй знову, щоб повернути жовтий. Для перестановки використовуй ≡. Нижні кнопки теж спрацьовують утриманням.",
                    pickTitleNew: "Хто працює завтра?", pickTitleTeam: "Склад списку",
                    pickNoteNew: "Познач співробітниць, які працюють завтра.", pickNoteTeam: "Позначки готовності решти збережуться.",
                    pickNone: "Обери хоча б одну", pickDone: "Готово · {n}", cancel: "Скасувати",
                    rowReady: "готовий", rowTodo: "треба підготувати", dragHandle: "Перемістити {name}",
                    settings: "Налаштування", close: "Закрити", languageLabel: "Мова", sound: "Звук",
                    testHaptics: "Перевірити", haptics: "Тактильний відгук", depth: "Живі 3D-комірки", hdrGlow: "HDR-світіння", vividPalette: "Соковита палітра",
                    directory: "Довідник", addEmployee: "Додати співробітницю", namePlaceholder: "Ім'я",
                    add: "Додати", save: "Зберегти", edit: "Змінити", remove: "Видалити",
                    removeConfirm: "Видалити {name} з довідника?", removeNote: "Якщо вона є в поточному списку, рядок буде приховано.",
                    nameRequired: "Введи ім'я", storageWarning: "Не вдається зберігати на пристрої. Зміни зникнуть після закриття застосунку."
                )
            case .es:
                Pack(
                    mode: "Modo", menu: "Menú", counterLabel: "{done} de {total} listos",
                    emptyTitle: "La lista de mañana está vacía", emptyHint: "Elige a las camareras que trabajan mañana y prepara sus carritos.",
                    pickCleaners: "Elegir camareras", team: "Equipo", alphabet: "De la A a la Z", newList: "Nueva lista",
                    hint: "Mantén pulsado un nombre para marcar el carrito listo y otra vez para volver al amarillo. Usa ≡ para reordenar. Los botones de abajo también se activan manteniendo pulsado.",
                    pickTitleNew: "¿Quién trabaja mañana?", pickTitleTeam: "Equipo de la lista",
                    pickNoteNew: "Marca al personal que trabaja mañana.", pickNoteTeam: "Se conservan las marcas de quienes siguen.",
                    pickNone: "Elige al menos una", pickDone: "Listo · {n}", cancel: "Cancelar",
                    rowReady: "listo", rowTodo: "por preparar", dragHandle: "Mover a {name}",
                    settings: "Ajustes", close: "Cerrar", languageLabel: "Idioma", sound: "Sonido",
                    testHaptics: "Probar", haptics: "Respuesta háptica", depth: "Celdas 3D vivas", hdrGlow: "Brillo HDR", vividPalette: "Paleta viva",
                    directory: "Directorio", addEmployee: "Añadir persona", namePlaceholder: "Nombre",
                    add: "Añadir", save: "Guardar", edit: "Editar", remove: "Eliminar",
                    removeConfirm: "¿Eliminar a {name} del directorio?", removeNote: "Si está en la lista actual, su fila se ocultará.",
                    nameRequired: "Escribe un nombre", storageWarning: "No se puede guardar en el dispositivo. Los cambios se perderán al cerrar la app."
                )
            case .ht:
                Pack(
                    mode: "Mòd", menu: "Meni", counterLabel: "{done} sou {total} pare",
                    emptyTitle: "Lis demen an vid", emptyHint: "Chwazi fanm menaj ki travay demen yo epi prepare charyo yo.",
                    pickCleaners: "Chwazi fanm menaj", team: "Ekip", alphabet: "A rive Z", newList: "Nouvo lis",
                    hint: "Kenbe yon non pou make charyo a pare, kenbe ankò pou l tounen jòn. Sèvi ak ≡ pou chanje lòd. Bouton anba yo mache lè ou kenbe yo tou.",
                    pickTitleNew: "Ki moun ki travay demen?", pickTitleTeam: "Ekip lis la",
                    pickNoteNew: "Make anplwaye ki travay demen yo.", pickNoteTeam: "Mak pare moun ki rete yo ap kenbe.",
                    pickNone: "Chwazi omwen youn", pickDone: "Fini · {n}", cancel: "Anile",
                    rowReady: "pare", rowTodo: "pou prepare", dragHandle: "Deplase {name}",
                    settings: "Paramèt", close: "Fèmen", languageLabel: "Lang", sound: "Son",
                    testHaptics: "Teste", haptics: "Vibrasyon", depth: "Selil 3D vivan", hdrGlow: "Limyè HDR", vividPalette: "Koulè viv",
                    directory: "Repètwa", addEmployee: "Ajoute anplwaye", namePlaceholder: "Non",
                    add: "Ajoute", save: "Sove", edit: "Modifye", remove: "Efase",
                    removeConfirm: "Efase {name} nan repètwa a?", removeNote: "Si moun nan sou lis kounye a, liy li ap kache.",
                    nameRequired: "Ekri yon non", storageWarning: "Pa ka sove sou aparèy la. Chanjman yo ap pèdi lè aplikasyon an fèmen."
                )
            case .jam:
                Pack(
                    mode: "Mode", menu: "Menu", counterLabel: "{done} outa {total} ready",
                    emptyTitle: "Tumaro list empty", emptyHint: "Pick di housekeeper dem weh a work tumaro an get dem cart ready.",
                    pickCleaners: "Pick housekeeper", team: "Crew", alphabet: "A to Z", newList: "New list",
                    hint: "Hol a name fi mark di cart ready, hol it again fi tun it back yellow. Use ≡ fi move dem roun. Di bottom button dem work wen yuh hol dem too.",
                    pickTitleNew: "A who a work tumaro?", pickTitleTeam: "Di list crew",
                    pickNoteNew: "Tick di staff dem weh a work tumaro.", pickNoteTeam: "Di ready mark dem fi who stay a go keep.",
                    pickNone: "Pick at least one", pickDone: "Done · {n}", cancel: "Cancel",
                    rowReady: "ready", rowTodo: "need fi prepare", dragHandle: "Move {name}",
                    settings: "Settings", close: "Close", languageLabel: "Language", sound: "Sound",
                    testHaptics: "Test", haptics: "Vibrate", depth: "Live 3D cell dem", hdrGlow: "HDR glow", vividPalette: "Bright colour",
                    directory: "Staff book", addEmployee: "Add staff", namePlaceholder: "Name",
                    add: "Add", save: "Save", edit: "Change", remove: "Delete",
                    removeConfirm: "Delete {name} from di staff book?", removeNote: "If dem deh pon di list now, di row a go hide.",
                    nameRequired: "Put in a name", storageWarning: "Cyaan save pon dis phone. Di change dem a go lost wen di app close."
                )
            }
        }
    }
}
