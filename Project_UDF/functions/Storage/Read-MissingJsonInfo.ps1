function Read-MissingJsonInfo {
    $hHashtableParams = [ordered]@{
        "Request ID" = @{regex = "^[0-9]+$"}
        "PKI server name" = @{regex = "^[A-Za-z0-9_.-]+$"}
        "CA Name" = @{regex = "[A-Za-z0-9_. -]+"}
    }
    return Read-CLIDialogHashtable -Properties $hHashtableParams -Header "Can't find request ID and CA Name in the json files. Please enter missing info:"
}
