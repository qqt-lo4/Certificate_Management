function Get-OpenSSLLocation {
    return (Get-ScriptDir -ToolsDir -ToolName "OpenSSL-Win64") + "\openssl.exe"
}
