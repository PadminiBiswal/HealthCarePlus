/**
 * @description Utility class to retrieve Trigger_Setting__c custom settings
 * Provides cached access and default values to avoid repeated SOQL queries
 * 
 * BEST PRACTICE: Never query custom settings directly in triggers
 * Always use a wrapper class like this for performance
 */

public class TriggerSettings {

    // Cache the settings to avoid repeated queries

    private static Trigger_Setting__c Settings;

    /**
     * @description Get the trigger settings (cached)
     * @return Trigger_Setting__c - Organization-level settings
     */

    private static Trigger_Setting__c getSettings() {
        if (Settings == null) {
            Settings = Trigger_Setting__c.getOrgDefaults();

           // If no org defaults exist, create default values
            if (Settings == null) {
                Settings = new Trigger_Setting__c(
                    Patient_Trigger_Enabled__c       = true,
                    Execute_EHR_Sync__c             = true,
                    Execute_Audit_Logging__c        = true,
                    EHR_Endpoint__c                 = 'https://fake-ehr-api.example.com/patients',
                    Max_Login_Attempts__c           = 3,
                    Session_Timeout_Minutes__c      = 60,
                    Enable_Compliance_Monitoring__c = true
                );
            }
        }
        return Settings;
    }

    /**
     * @description Check if Patient trigger is enabled
     * @return Boolean - True if enabled (default: true)
     */
    public static Boolean isPatientTriggerEnabled() {
        return getSettings().Patient_Trigger_Enabled__c != null ? 
               getSettings().Patient_Trigger_Enabled__c : true;
    }

     /**
     * @description Check if EHR sync should execute
     * @return Boolean - True if enabled (default: true)
     */
    public static Boolean isEHRSyncEnabled() {
        return getSettings().Execute_EHR_Sync__c != null ? 
               getSettings().Execute_EHR_Sync__c : true;
    }

    /**
     * @description Check if audit logging should execute
     * @return Boolean - True if enabled (default: true)
     */

    public static Boolean isAuditLoggingEnabled() {
        return getSettings().Execute_Audit_Logging__c != null ? 
               getSettings().Execute_Audit_Logging__c : true;
    }

    /**
     * @description Check if compliance monitoring is enabled
     * @return Boolean - True if enabled (default: true)
     */

    public static Boolean isComplianceMonitoringEnabled() {
        return getSettings().Enable_Compliance_Monitoring__c != null ? 
               getSettings().Enable_Compliance_Monitoring__c : true;
    }

     /**
     * @description Get EHR endpoint URL
     * @return String - EHR API endpoint
     */

    public static String getEHREndpoint() {
        return getSettings().EHR_Endpoint__c != null ? 
               getSettings().EHR_Endpoint__c : 'https://fake-ehr-api.example.com/patients';
    }

    /**
     * @description Get max login attempts
     * @return Integer - Max attempts (default: 3)
     */

    public static Integer getMaxLoginAttempts() {
        return getSettings().Max_Login_Attempts__c != null ? 
               Integer.valueOf(getSettings().Max_Login_Attempts__c) : 3;
    }

    /**
     * @description Get session timeout in minutes
     * @return Integer - Timeout in minutes (default: 60)
     */

    public static Integer getSessionTimeoutMinutes() {
        return getSettings().Session_Timeout_Minutes__c != null ? 
               Integer.valueOf(getSettings().Session_Timeout_Minutes__c) : 60;
    }

     /**
     * @description Reset cache (useful for testing)
     */

    @TestVisible
    private static void resetCache() {
        settings = null;
    }
}
