// Starting a round. Everything is optional: with nothing typed it is 18 holes of par 72,
// scored gross. Rating and slope come off the golfer's scorecard — no course database.
import SwiftUI
import SwingKit

struct RoundSetupSheet: View {
    var onStart: (SavedRound) -> Void
    @State private var setup: RoundSetup
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Field?

    private enum Field: Hashable {
        case course, par, rating, slope, index
    }

    init(initial: RoundSetup = RoundSetup(), onStart: @escaping (SavedRound) -> Void) {
        self.onStart = onStart
        _setup = State(initialValue: initial)
    }

    var body: some View {
        ZStack {
            Color.bone.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        MicroLabel("New round")
                        Spacer()
                        Button {
                            dismiss()
                        } label: {
                            CrossGlyph().stroke(Color.ink45, style: .init(lineWidth: 1.6, lineCap: .round))
                                .frame(width: 11, height: 11)
                                .frame(width: 34, height: 34)
                                .background(Circle().strokeBorder(Color.ink08, lineWidth: 1))
                                .contentShape(Circle())
                        }
                        .buttonStyle(PressScaleStyle())
                        .accessibilityLabel("Close")
                    }

                    Text("Where are you playing?")
                        .font(Type.display(28))
                        .foregroundStyle(Color.ink)
                        .padding(.top, 22)

                    field("Course", text: $setup.courseName, prompt: "Optional", field: .course)
                        .textInputAutocapitalization(.words)
                        .padding(.top, 20)

                    MicroLabel("Holes").padding(.top, 24)
                    HStack(spacing: 8) {
                        holesChip(18)
                        holesChip(9)
                        Spacer()
                    }
                    .padding(.top, 10)

                    field("Par", text: $setup.parText, prompt: "\(setup.defaultPar)", field: .par)
                        .keyboardType(.numberPad)
                        .padding(.top, 24)

                    MicroLabel("From the scorecard").padding(.top, 30)
                    Text("Course rating and slope let this round count toward your handicap estimate. Leave them blank to just keep score.")
                        .font(Type.ui(12.5))
                        .lineSpacing(3)
                        .foregroundStyle(Color.ink45)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8)
                    HStack(alignment: .top, spacing: 16) {
                        field("Course rating", text: $setup.ratingText, prompt: "71.4", field: .rating)
                            .keyboardType(.decimalPad)
                        field("Slope", text: $setup.slopeText, prompt: "128", field: .slope)
                            .keyboardType(.numberPad)
                    }
                    .padding(.top, 16)

                    field("Your handicap index", text: $setup.indexText, prompt: "Optional", field: .index)
                        .keyboardType(.numbersAndPunctuation)
                        .padding(.top, 24)
                    Text("With an index, the card also shows net score and Stableford points.")
                        .font(Type.ui(12.5))
                        .foregroundStyle(Color.ink45)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8)

                    ForEach(setup.problems, id: \.self) { problem in
                        Text(problem)
                            .font(Type.ui(12.5))
                            .foregroundStyle(Color.brickText)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 14)
                    }

                    PrimaryButton("Tee off") {
                        focused = nil
                        onStart(setup.makeRound())
                    }
                    .disabled(!setup.problems.isEmpty)
                    .opacity(setup.problems.isEmpty ? 1 : 0.35)
                    .accessibilityIdentifier("beginRound")
                    .padding(.top, 28)
                }
                .padding(.horizontal, 24)
                .padding(.top, 22)
                .padding(.bottom, 44)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func field(_ label: String, text: Binding<String>, prompt: String, field: Field) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            MicroLabel(label)
            TextField("", text: text, prompt: Text(prompt).foregroundStyle(Color.ink25))
                .font(Type.display(22))
                .foregroundStyle(Color.ink)
                .tint(Color.fairwayDeep)
                .autocorrectionDisabled()
                .focused($focused, equals: field)
                .accessibilityLabel(label)
            Hairline()
        }
    }

    private func holesChip(_ count: Int) -> some View {
        let isSelected = setup.holes == count
        return Button {
            setup.holes = count
        } label: {
            Text("\(count)")
                .font(Type.ui(13, .medium))
                .foregroundStyle(isSelected ? Color.bone : Color.ink70)
                .padding(.horizontal, 18)
                .padding(.vertical, 9)
                .background(Capsule().fill(isSelected ? Color.ink : Color.sand))
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel("\(count) holes")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
