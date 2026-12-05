import SwiftUI

struct StructureStepView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var wizard: WizardState

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            StepHeader(
                eyebrow: "Step 1",
                title: "Choose your structure",
                subtitle: "How do you want to shape the story?")

            CardGrid(data: ScriptStructure.allCases, columns: 2) { structure in
                SelectionCard(
                    isSelected: wizard.structure == structure,
                    action: {
                        wizard.structure = structure
                        wizard.forceNext()
                    }
                ) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: structure.symbol)
                                .font(.system(size: settings.scaled(26)))
                                .foregroundStyle(.tint)
                            Spacer()
                            if wizard.structure == structure {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.tint)
                            }
                        }
                        Text(structure.title)
                            .font(.system(size: settings.scaled(17), weight: .bold))
                        Text(structure.subtitle)
                            .font(.system(size: settings.scaled(11), weight: .medium))
                            .foregroundStyle(.tint)
                        Text(structure.blurb)
                            .font(.system(size: settings.scaled(12)))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}
