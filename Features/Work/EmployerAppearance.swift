import SwiftUI

enum EmployerIcon: String, CaseIterable {
    case briefcase
    case building = "building.2"
    case storefront
    case computer = "laptopcomputer"

    var title: LocalizedStringKey {
        switch self {
        case .briefcase: "Briefcase"
        case .building: "Building"
        case .storefront: "Storefront"
        case .computer: "Computer"
        }
    }
}
