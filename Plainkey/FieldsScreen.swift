import SwiftUI

/// The keyboard changes with the kind of field it types in.
struct FieldsScreen: View {
    @State private var email = ""
    @State private var number = ""
    @State private var decimal = ""
    @State private var url = ""

    var body: some View {
        Form {
            Section {
                TextField("Email", text: $email).keyboardType(.emailAddress)
                TextField("Web address", text: $url).keyboardType(.URL)
                TextField("Number", text: $number).keyboardType(.numberPad)
                TextField("Decimal", text: $decimal).keyboardType(.decimalPad)
            } footer: {
                Text("The keyboard changes its keys to suit each field.")
            }
            Section {
                NavigationLink("Password and phone") { SystemKeyboardFields() }
            } footer: {
                Text("iOS always uses its own keyboard for these.")
            }
        }
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .navigationTitle("Other fields")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// On their own screen because a password field makes iOS treat the whole
/// form as a login, which can replace the keyboard in its other fields too.
private struct SystemKeyboardFields: View {
    @State private var password = ""
    @State private var phone = ""

    var body: some View {
        Form {
            SecureField("Password", text: $password)
            TextField("Phone", text: $phone).keyboardType(.phonePad)
        }
        .navigationTitle("Password and phone")
        .navigationBarTitleDisplayMode(.inline)
    }
}
