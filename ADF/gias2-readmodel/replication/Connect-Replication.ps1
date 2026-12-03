[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$SourceHost,
    [Parameter(Mandatory)][string]$TargetHost,
    [Parameter(Mandatory)][string]$PublisherHost,
    [Parameter(Mandatory)][pscredential]$SourceCredential,
    [Parameter(Mandatory)][pscredential]$TargetCredential,
    [string]$SourceDatabase='GIAS2TestdB',
    [string]$TargetDatabase='ReadReplicaTestFullE2E',
    [int]$SourcePort=5432,
    [int]$TargetPort=5432,
    [string]$Psql='psql'
)
$ErrorActionPreference='Stop'
function ConvertTo-ConnectionValue([string]$Value) {
    return "'" + $Value.Replace('\', '\\').Replace("'", "\'") + "'"
}
function ConvertTo-SqlLiteral([string]$Value) {
    return "E'" + $Value.Replace('\', '\\').Replace("'", "''") + "'"
}
$replicationPassword=[Convert]::ToBase64String([Security.Cryptography.RandomNumberGenerator]::GetBytes(48))
$slotCreated=$false
$slotLsn=$null
function Invoke-Sql([string]$Server,[int]$Port,[string]$Database,[pscredential]$Credential,[string]$Sql) {
    $start=[Diagnostics.ProcessStartInfo]::new($Psql)
    $start.UseShellExecute=$false;$start.CreateNoWindow=$true
    $start.RedirectStandardInput=$true;$start.RedirectStandardOutput=$true;$start.RedirectStandardError=$true
    foreach($argument in @('-X','-q','-A','-t','-v','ON_ERROR_STOP=1','-h',$Server,'-p',"$Port",'-U',$Credential.UserName,'-d',"dbname=$(ConvertTo-ConnectionValue $Database)",'-f','-')) {
        $start.ArgumentList.Add($argument)
    }
    $start.Environment['PGPASSWORD']=$Credential.GetNetworkCredential().Password
    $start.Environment['PGSSLMODE']='require';$start.Environment['PGCONNECT_TIMEOUT']='20'
    $process=[Diagnostics.Process]::Start($start)
    $start.Environment.Remove('PGPASSWORD')|Out-Null
    $output=$process.StandardOutput.ReadToEndAsync();$errorOutput=$process.StandardError.ReadToEndAsync()
    $process.StandardInput.Write($Sql);$process.StandardInput.Close();$process.WaitForExit()
    if($process.ExitCode -ne 0) {
        $message=$errorOutput.Result.Replace($replicationPassword,'[redacted]')
        $password=$Credential.GetNetworkCredential().Password
        if($password) { $message=$message.Replace($password,'[redacted]') }
        throw $message
    }
    return $output.Result.Trim()
}
try {
    if([string]::IsNullOrWhiteSpace($SourceDatabase) -or [string]::IsNullOrWhiteSpace($TargetDatabase)) {
        throw 'SourceDatabase and TargetDatabase must be supplied.'
    }
    if($PublisherHost -notmatch '^[a-zA-Z0-9.-]+$') { throw 'Invalid publisher hostname.' }
    $sourceCheck=Invoke-Sql $SourceHost $SourcePort $SourceDatabase $SourceCredential "SELECT count(*) FROM pg_replication_slots WHERE slot_name='epr_gias2_read_model';"
    $targetCheck=Invoke-Sql $TargetHost $TargetPort $TargetDatabase $TargetCredential "SELECT count(*) FROM pg_subscription WHERE subslotname='epr_gias2_read_model' OR subname='epr_gias2_read_model';"
    if($sourceCheck -ne '0' -or $targetCheck -ne '0') {
        throw 'Replication already exists; refusing to reset its slot or password.'
    }

    # Check target permissions and publication tables before changing a password or creating a slot.
    $tables=Invoke-Sql $SourceHost $SourcePort $SourceDatabase $SourceCredential @'
SELECT coalesce(json_agg(format('%I.%I',schemaname,tablename)),'[]'::json)
FROM pg_publication_tables WHERE pubname='epr_gias2_read_model';
'@ | ConvertFrom-Json
    if(-not $tables -or $tables.Count -ne 20) { throw 'The publisher must expose the expected 20 tables.' }
    $tableValues=($tables | ForEach-Object { '(' + (ConvertTo-SqlLiteral $_) + ')' }) -join ','
    $null=Invoke-Sql $TargetHost $TargetPort $TargetDatabase $TargetCredential @"
BEGIN;
GRANT pg_create_subscription TO CURRENT_USER;
DO `$`$ BEGIN
    IF NOT has_database_privilege(current_user,current_database(),'CREATE') THEN
        RAISE EXCEPTION 'Subscriber login needs CREATE on the target database';
    END IF;
    IF EXISTS(SELECT FROM (VALUES $tableValues) required(name) WHERE to_regclass(name) IS NULL) THEN
        RAISE EXCEPTION 'Subscriber tables are missing; install its schemas before connecting replication';
    END IF;
END `$`$;
ROLLBACK;
"@
    $null=Invoke-Sql $SourceHost $SourcePort $SourceDatabase $SourceCredential @"
BEGIN;
ALTER ROLE epr_gias2_replication PASSWORD '$replicationPassword';
DO `$`$ BEGIN
    IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='epr_gias2_replication' AND rolcanlogin AND rolreplication)
       OR NOT has_database_privilege('epr_gias2_replication',current_database(),'CONNECT')
       OR EXISTS(SELECT FROM pg_publication_tables WHERE pubname='epr_gias2_read_model'
                 AND (NOT has_schema_privilege('epr_gias2_replication',schemaname,'USAGE')
                      OR NOT has_table_privilege('epr_gias2_replication',format('%I.%I',schemaname,tablename),'SELECT'))) THEN
        RAISE EXCEPTION 'Replication role needs LOGIN, REPLICATION and access to all published tables';
    END IF;
END `$`$;
ROLLBACK;
"@

    $null=Invoke-Sql $SourceHost $SourcePort $SourceDatabase $SourceCredential "ALTER ROLE epr_gias2_replication PASSWORD '$replicationPassword';"
    $replicationCredential=[pscredential]::new('epr_gias2_replication',(ConvertTo-SecureString $replicationPassword -AsPlainText -Force))
    $slot=Invoke-Sql $SourceHost $SourcePort $SourceDatabase $replicationCredential "SELECT row_to_json(s) FROM pg_create_logical_replication_slot('epr_gias2_read_model','pgoutput') s;" | ConvertFrom-Json
    $slotCreated=$true
    $slotLsn=$slot.lsn
    $connection="host=$PublisherHost port=5432 dbname=$(ConvertTo-ConnectionValue $SourceDatabase) user=epr_gias2_replication password=$replicationPassword sslmode=require connect_timeout=20 application_name=epr_gias2_read_model"
    $null=Invoke-Sql $TargetHost $TargetPort $TargetDatabase $TargetCredential "BEGIN; GRANT pg_create_subscription TO CURRENT_USER; CREATE SUBSCRIPTION epr_gias2_read_model CONNECTION $(ConvertTo-SqlLiteral $connection) PUBLICATION epr_gias2_read_model WITH(create_slot=false,slot_name='epr_gias2_read_model',copy_data=true,enabled=true,streaming=off); COMMIT;"
    Write-Output 'Subscription created. Wait for all 20 tables to synchronise before activating projections.'
} catch {
    $setupError=$_
    if($slotCreated) {
        try {
            # A lost CREATE SUBSCRIPTION response is ambiguous: retain the slot if either server has a reference.
            $targetReferences=Invoke-Sql $TargetHost $TargetPort $TargetDatabase $TargetCredential "SELECT count(*) FROM pg_subscription WHERE subslotname='epr_gias2_read_model' OR subname='epr_gias2_read_model';"
            $sourceReferences=Invoke-Sql $SourceHost $SourcePort $SourceDatabase $SourceCredential "SELECT count(*) FROM pg_subscription WHERE subslotname='epr_gias2_read_model';"
            if($targetReferences -ne '0' -or $sourceReferences -ne '0') {
                Write-Warning 'A subscription may use the slot; retained it for investigation. Do not rerun or reset its password.'
            } else {
                $removed=Invoke-Sql $SourceHost $SourcePort $SourceDatabase $replicationCredential @"
SELECT count(*) FROM (
    SELECT pg_drop_replication_slot(slot_name)
    FROM pg_replication_slots
    WHERE slot_name='epr_gias2_read_model' AND database=current_database() AND plugin='pgoutput'
      AND NOT active AND confirmed_flush_lsn=$(ConvertTo-SqlLiteral $slotLsn)::pg_lsn
      AND NOT EXISTS(SELECT FROM pg_subscription WHERE subslotname='epr_gias2_read_model')
) removed;
"@
                if($removed -eq '1') { Write-Warning 'Removed the unused slot created by this failed attempt. Fix the error before retrying.' }
                else { Write-Warning 'The slot is active or has changed; retained it for investigation.' }
            }
        } catch {
            Write-Warning 'Could not prove the slot is unused; retained it. Check subscriptions and WAL retention before retrying.'
        }
    }
    throw $setupError
} finally {
    $replicationPassword=$null;$connection=$null;$replicationCredential=$null
}
