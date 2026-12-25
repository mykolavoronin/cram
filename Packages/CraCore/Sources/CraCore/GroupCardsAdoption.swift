extension AppSettings {
    /// Turns Open folders on cards on, once per data folder: groups that nest on colored cards are how Cra starts
    /// (after Dia, Elena, 25 Dec 2026), for a new install and for settings saved while the default was off. The mark
    /// goes with it, so turning the switch off afterwards lasts. Returns whether anything changed.
    ///
    /// The app calls it at launch. The decoder and the store leave the setting as saved.
    public mutating func adoptGroupCards() -> Bool {
        guard !groupCardsAdopted else { return false }
        groupCardsAdopted = true
        folderCards = true
        return true
    }

    /// Turns Tab card on hover on, once per data folder, as `adoptGroupCards` does (Elena's recording of Dia, 25 Dec 2026).
    public mutating func adoptTabHoverCard() -> Bool {
        guard !tabHoverCardAdopted else { return false }
        tabHoverCardAdopted = true
        tabHoverCard = true
        return true
    }
}
