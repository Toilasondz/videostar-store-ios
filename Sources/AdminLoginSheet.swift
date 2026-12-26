import SwiftUI

struct AdminLoginSheet: View {
    @ObservedObject var auth: AuthSession
    var onSuccess: () -> Void
    @Environment(\.presentationMode) private var presentationMode

    @State private var userInput: String = ""
    @State private var passInput: String = ""
    @State private var isChecking: Bool = false
    @State private var errorMsg: String? = nil

    var body: some View {
        CompatNavigation {
            ZStack {
                MotionPoolBackground(dimOpacity: 0.56)

                VStack(spacing: 16) {
                    if let icon = UIImage(named: "hachiware_icon") {
                        Image(uiImage: icon)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 58, height: 58)
                            .shadow(color: VSTheme.accent.opacity(0.6), radius: 8)
                    }

                    Text("Đăng nhập quản trị")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(.white)

                    VStack(spacing: 11) {
                        CompatTextField(placeholder: "Tài khoản", text: $userInput, autoCapNone: true)
                            .padding(13)
                            .background(VSTheme.cardBottom.opacity(0.8))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(VSTheme.border, lineWidth: 1)
                            )

                        CompatTextField(placeholder: "Mật khẩu", text: $passInput, isSecure: true)
                            .padding(13)
                            .background(VSTheme.cardBottom.opacity(0.8))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(VSTheme.border, lineWidth: 1)
                            )
                    }

                    if let err = errorMsg {
                        Text(err)
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundColor(Color(red: 1.0, green: 0.45, blue: 0.45))
                    }

                    Button {
                        handleLogin()
                    } label: {
                        HStack {
                            if isChecking {
                                ProgressView()
                                    .progressViewStyle(CircularProgressViewStyle(tint: VSTheme.pillText))
                            } else {
                                Text("Đăng nhập")
                                    .font(.system(size: 15, weight: .bold))
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(VSTheme.accent)
                        .foregroundColor(VSTheme.pillText)
                        .clipShape(RoundedRectangle(cornerRadius: 13))
                        .shadow(color: VSTheme.accent.opacity(0.45), radius: 10, x: 0, y: 2)
                    }
                    .disabled(isChecking || userInput.isEmpty || passInput.isEmpty)
                    .opacity((isChecking || userInput.isEmpty || passInput.isEmpty) ? 0.5 : 1)
                }
                .padding(20)
                .vsGlassCard(cornerRadius: 24)
                .padding(18)
            }
            .navigationBarTitle("", displayMode: .inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Đóng") {
                        presentationMode.wrappedValue.dismiss()
                    }
                    .foregroundColor(VSTheme.accent)
                }
            }
        }
        .compatTint(VSTheme.accent)
    }

    private func handleLogin() {
        isChecking = true
        errorMsg = nil
        auth.login(
            user: userInput.trimmingCharacters(in: .whitespacesAndNewlines),
            pass: passInput.trimmingCharacters(in: .whitespacesAndNewlines)
        ) { ok in
            isChecking = false
            if ok {
                presentationMode.wrappedValue.dismiss()
                onSuccess()
            } else {
                errorMsg = "Sai tài khoản hoặc mật khẩu."
            }
        }
    }
}
