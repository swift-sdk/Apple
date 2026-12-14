@_spi(Testing)
public struct NumbersNativeBNCFormatReference:
    Equatable,
    Sendable
{
    public let family:
        NumbersNativeCellFormatFamily

    public let key:
        UInt32

    public init(
        family: NumbersNativeCellFormatFamily,
        key: UInt32
    ) {
        self.family = family
        self.key = key
    }
}

@_spi(Testing)
public enum NumbersNativeBNCFormatSelector {
    public static func select(
        _ references:
            [NumbersNativeBNCFormatReference],
        suggestedFormatKind: UInt32?,
        cellType: UInt8,
        controlCellSpecKey: UInt32?,
        context: String
    ) throws -> NumbersNativeBNCFormatReference? {
        guard references.count > 1 else {
            return references.first
        }

        if let suggestedFormatKind {
            let family =
                try family(
                    for:
                        suggestedFormatKind,
                    context:
                        context
                )

            let matches =
                references.filter {
                    $0.family == family
                }

            guard matches.count == 1 else {
                throw NumbersObjectGraphError
                    .invalidObjectGraph(
                        "\(context): BNC-v5 suggested format kind \(suggestedFormatKind) selects \(family.rawValue), but \(matches.count) matching specialized references were present"
                    )
            }

            return matches[0]
        }

        if
            cellType == 0,
            controlCellSpecKey != nil
        {
            let matches =
                references.filter {
                    $0.family == .text
                }

            guard matches.count == 1 else {
                throw NumbersObjectGraphError
                    .invalidObjectGraph(
                        "\(context): BNC-v5 empty control-backed cell has \(references.count) specialized references but \(matches.count) text references"
                    )
            }

            return matches[0]
        }

        // An empty, non-control cell keeps the formats it held before it was
        // cleared; with no value there is nothing to render with them.
        if cellType == 0 {
            return nil
        }

        // Numbers keeps the formats a cell had before (so switching back
        // restores them); without a suggested kind, the one in effect is the
        // one of the value's own family. Control-backed cells (pop-up menus,
        // sliders, …) are not characterized and stay fail-closed.
        if
            controlCellSpecKey == nil,
            let families =
                valueFamilies(
                    for:
                        cellType
                )
        {
            let matches =
                references.filter {
                    families.contains($0.family)
                }

            if matches.count == 1 {
                return matches[0]
            }
        }

        throw NumbersObjectGraphError
            .invalidObjectGraph(
                "\(context): BNC-v5 cell of type \(cellType) contains \(references.count) simultaneous specialized format references (\(references.map(\.family.rawValue).joined(separator: ", "))) without a characterized selector"
            )
    }

    private static func valueFamilies(
        for cellType: UInt8
    ) -> Set<NumbersNativeCellFormatFamily>? {
        switch cellType {
        case 2, 10:
            return [
                .number,
                .currency,
            ]

        case 3, 9:
            return [
                .text,
            ]

        case 5:
            return [
                .date,
            ]

        case 6:
            return [
                .boolean,
            ]

        case 7:
            return [
                .duration,
            ]

        default:
            return nil
        }
    }

    private static func family(
        for suggestedFormatKind: UInt32,
        context: String
    ) throws -> NumbersNativeCellFormatFamily {
        switch suggestedFormatKind {
        case 1:
            return .number

        case 2:
            return .currency

        case 3:
            return .date

        case 4:
            return .duration

        case 5:
            return .text

        case 6:
            return .boolean

        default:
            throw NumbersObjectGraphError
                .invalidObjectGraph(
                    "\(context): BNC-v5 suggested format kind \(suggestedFormatKind) is not characterized"
                )
        }
    }
}
