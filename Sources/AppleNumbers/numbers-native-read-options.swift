import Foundation

/// How the native reader treats presentation it has not characterized
/// (a cell's display format, its formatted string or its formula text; the
/// formula's computed result is the value). Values are always
/// decoded strictly; only presentation can fall back.
@_spi(Testing)
public struct NumbersNativeReadOptions:
    Sendable
{
    public enum Presentation:
        Sendable
    {
        /// Fail the read on uncharacterized presentation (parity tests).
        case strict

        /// Keep the value; report the cell and use `.automatic` / no
        /// formatted string (imports, which need values, not display).
        case valuesFirst(
            report: @Sendable (NumbersPresentationFallback) -> Void
        )
    }

    public let presentationPolicy:
        Presentation

    public init(
        presentation: Presentation
    ) {
        self.presentationPolicy = presentation
    }

    public static let strict = Self(
        presentation: .strict
    )

    func presentation<T>(
        _ stage: NumbersPresentationFallback.Stage,
        table: String,
        row: Int,
        column: Int,
        fallback: T,
        _ resolve: () throws -> T
    ) throws -> T {
        switch presentationPolicy {
        case .strict:
            return try resolve()

        case .valuesFirst(
            let report
        ):
            do {
                return try resolve()
            } catch {
                report(
                    NumbersPresentationFallback(
                        stage:
                            stage,
                        table:
                            table,
                        row:
                            row,
                        column:
                            column,
                        reason:
                            String(describing: error)
                    )
                )

                return fallback
            }
        }
    }
}

/// One cell whose presentation the reader could not characterize. Carries
/// no cell value.
@_spi(Testing)
public struct NumbersPresentationFallback:
    Sendable,
    Hashable
{
    public enum Stage:
        String,
        Sendable,
        Hashable
    {
        case format
        case formatted
        case formula
    }

    public let stage: Stage
    public let table: String
    public let row: Int
    public let column: Int
    public let reason: String
}
