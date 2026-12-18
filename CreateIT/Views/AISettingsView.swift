import SwiftUI

/// View for configuring the AI server. Works with any local LLM server that
/// speaks an OpenAI-compatible API (LM Studio, Ollama, llama.cpp, Jan, etc.).
struct AISettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var ai: AIAssistant
    @Environment(\.dismiss) private var dismiss
    
    // MARK: - Body
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Image(systemName: "brain.head.profile")
                    .font(.system(size: settings.scaled(17)))
                    .foregroundStyle(.tint)
                Text("Local AI Assistant")
                    .font(.system(size: settings.scaled(17), weight: .bold))
                Spacer()
                
                // Close button with model selection indicator
                Button(action: { dismiss() }) {
                    HStack(spacing: 6) {
                        if !ai.model.isEmpty && ai.connection == .connected(modelCount: 0) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: settings.scaled(14)))
                                .foregroundStyle(.green)
                        }
                        Text("Select Server & Model")
                            .font(.system(size: settings.scaled(12), weight: .medium))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        Capsule()
                            .fill(ai.model.isEmpty || ai.connection == .connected(modelCount: 0) ? Color.secondary.opacity(0.2) : Color.green.opacity(0.2))
                    )
                    .foregroundStyle(ai.model.isEmpty || ai.connection == .connected(modelCount: 0) ? Color.secondary : Color.green)
                }
                .buttonStyle(.plain)

                // Explicit Close button — the sheet had no obvious way out.
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: settings.scaled(18)))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .help("Close")
            }
            
            Text("Connect to any AI server with an OpenAI-compatible API — local (LM Studio, Ollama, llama.cpp, Jan) or remote (OpenAI, OpenRouter, your own endpoint).")
                .font(.system(size: settings.scaled(12)))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            
            // Server URL field
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("API URL")
                        .font(.system(size: settings.scaled(13)))
                    Spacer()
                    Button("Auto") { ai.baseURL = AIAssistant.defaultBaseURL }
                        .buttonStyle(.bordered)
                }
                TextField("https://api.example.com/v1", text: $ai.baseURL)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                Text("Any OpenAI-compatible endpoint. Local default: \(AIAssistant.defaultBaseURL) (LM Studio). Ollama: http://127.0.0.1:11434.")
                    .font(.system(size: settings.scaled(10)))
                    .foregroundStyle(.secondary)
            }

            // API key field — optional.
            VStack(alignment: .leading, spacing: 8) {
                Text("API Key")
                    .font(.system(size: settings.scaled(13)))
                SecureField("Optional — leave blank if not required", text: $ai.apiKey)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                Text("Sent as a Bearer token. Required by some remote providers (OpenAI, OpenRouter); blank works for local servers.")
                    .font(.system(size: settings.scaled(10)))
                    .foregroundStyle(.secondary)
            }
            
            // Test connection button
            HStack {
                Button {
                    Task { await ai.testConnection() }
                } label: {
                    Label("Connect to AI Server", systemImage: "antenna.radiowaves.left.and.right")
                }
                .buttonStyle(.borderedProminent)
                
                connectionStatus
                
                Spacer()
            }
            
            // Model selection
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Model").font(.system(size: settings.scaled(13)))
                    Spacer()
                    Button {
                        Task { await ai.testConnection() }
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                }
                
                if ai.availableModels.isEmpty {
                    emptyModelState
                } else {
                    Picker("Model", selection: $ai.model) {
                        ForEach(ai.availableModels, id: \.id) { model in
                            Text(model.displayName).tag(model.id)
                        }
                    }
                }
            }
            
            // Assist mode picker
            VStack(alignment: .leading, spacing: 8) {
                Text("Assist Mode").font(.system(size: settings.scaled(13)))

                Picker("Assist Mode", selection: $ai.assistMode) {
                    ForEach(AIAssistMode.orderedCases) { mode in
                        Label(mode.rawValue, systemImage: mode.symbol).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Text(ai.assistMode.description)
                    .font(.system(size: settings.scaled(10)))
                    .foregroundStyle(.secondary)

                // AI content marking toggle (relevant for Write mode).
                Toggle(isOn: $ai.markAIContent) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Mark AI-written content")
                            .font(.system(size: settings.scaled(12)))
                        Text("Show text generated in Write mode in italics with a distinct font, so writers know what the AI wrote.")
                            .font(.system(size: settings.scaled(10)))
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.checkbox)
            }

            // Temperature control
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Temperature").font(.system(size: settings.scaled(13)))
                    Spacer()
                    Text(String(format: "%.2f", ai.temperature))
                        .font(.system(size: settings.scaled(10)))
                        .foregroundStyle(.secondary)
                }
                
                Slider(value: $ai.temperature, in: 0...2, step: 0.1)
                    .padding(.horizontal, 4)
            }
        }
        .padding(24)
        .onAppear {
            // Initialize the base URL if empty.
            if ai.baseURL.isEmpty {
                ai.baseURL = AIAssistant.defaultBaseURL
            }
            // Load any persisted models for display
            ai.loadPersistedModels()
        }
    }
    
    // MARK: - Helpers
    
    private var connectionStatus: some View {
        Group {
            switch ai.connection {
            case .unknown:
                Text("Not tested").foregroundColor(.secondary)
            case .connecting:
                HStack { ProgressView(); Text("Testing...") }
            case .connected(let modelCount):
                Text("Connected ✓ (\(modelCount) models)").foregroundColor(.green)
            case .failed(let msg):
                Text("Failed: \(msg)").foregroundColor(.red)
            }
        }
    }
    
    private var emptyModelState: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                Text(emptyModelsMessage)
                    .font(.system(size: settings.scaled(12), weight: .medium))
            }
            
            Text(setupInstructions)
                .font(.system(size: settings.scaled(10)))
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.orange.opacity(0.1))
        )
    }
    
    private var emptyModelsMessage: String {
        "No models found. Make sure your server is running and a model is loaded."
    }
    
    private var setupInstructions: String {
        """
        Examples:
         • LM Studio — load a model, click "Start Server" (port 1234)
         • Ollama — run `ollama pull llama3`, server on port 11434
         • Any OpenAI-compatible server (llama.cpp, Jan, LocalAI…)
        """
    }
}

// MARK: - Server Configuration Subview

/// Simple view containing a text field for editing the base URL.
struct ServerConfigurationView: View {
    @EnvironmentObject private var settings: AppSettings
    @Binding var baseURL: String
    
    var body: some View {
        VStack(alignment: .leading) {
            Text("Base URL")
                .font(.system(size: settings.scaled(13)))
            TextField(
                "e.g., http://localhost:1234",
                text: $baseURL
            )
                .textFieldStyle(RoundedBorderTextFieldStyle())
        }
    }
}

// MARK: - Preview

struct AISettingsView_Previews: PreviewProvider {
    static var previews: some View {
        AISettingsView()
    }
}