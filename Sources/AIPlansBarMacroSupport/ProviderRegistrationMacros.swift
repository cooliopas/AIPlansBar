@attached(peer, names: prefixed(_AIPlansBarDescriptorRegistration_))
public macro ProviderDescriptorRegistration() = #externalMacro(
    module: "AIPlansBarMacros",
    type: "ProviderDescriptorRegistrationMacro")

@attached(member, names: named(descriptor))
public macro ProviderDescriptorDefinition() = #externalMacro(
    module: "AIPlansBarMacros",
    type: "ProviderDescriptorDefinitionMacro")

@attached(peer, names: prefixed(_AIPlansBarImplementationRegistration_))
public macro ProviderImplementationRegistration() = #externalMacro(
    module: "AIPlansBarMacros",
    type: "ProviderImplementationRegistrationMacro")
