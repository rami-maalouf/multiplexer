// resolve the target and its context in the same visible snapshot. a raw timeline
// event can be hidden by a history clear or have no corresponding message row.
func revealEvent(_ eventId: String, in rows: [(id: String, eventId: String)], context: Int,
                 firstShown: inout String?) -> String? {
    guard !eventId.isEmpty, let target = rows.firstIndex(where: { $0.eventId == eventId }) else { return nil }
    let start = max(0, target - max(0, context))
    let current = rows.firstIndex { $0.id == firstShown } ?? rows.count
    if start < current { firstShown = rows[start].id }
    return rows[target].id
}
