/**
 * @description Service class for sending notifications
 * Handles Tasks, Emails, and Chatter notifications for care team
 * 
 * FEATURES:
 * - Create tasks for care team
 * - Send email notifications
 * - Post to Chatter (optional)
 * - Bulk-safe operations
 */
public class NotificationService {
    
    /**
     * @description Notify care team about patient status changes
     * Creates tasks for Primary Care Physician
     * @param patients - Patients whose status changed
     * @param statusChangeReason - Reason for notification (e.g., "Status changed to Active")
     */
    public static void notifyCareTeamStatusChange(List<Patient__c> patients, String statusChangeReason) {
        List<Task> tasksToCreate = new List<Task>();
        List<Id> userIdsToNotify = new List<Id>();
        Map<Id, String> userToPatientInfo = new Map<Id, String>();
        
        for(Patient__c patient : patients) {
            // Only notify if Primary Care Physician is assigned
            if(patient.Primary_Care_Physician__c != null) {
                // Create task
                Task t = new Task(
                    WhoId = patient.Id,
                    OwnerId = patient.Primary_Care_Physician__c,
                    Subject = 'Patient Status Changed: ' + patient.First_Name__c + ' ' + patient.Last_Name__c,
                    Description = buildStatusChangeDescription(patient, statusChangeReason),
                    Priority = getTaskPriority(patient.Status__c),
                    Status = 'Not Started',
                    ActivityDate = Date.today().addDays(1)
                );
                tasksToCreate.add(t);
                
                // Track for email notification
                userIdsToNotify.add(patient.Primary_Care_Physician__c);
                userToPatientInfo.put(
                    patient.Primary_Care_Physician__c,
                    patient.First_Name__c + ' ' + patient.Last_Name__c + ' (MRN: ' + patient.Medical_Record_Number__c + ')'
                );
            }
        }
        
        // Insert tasks
        if(!tasksToCreate.isEmpty()) {
            try {
                insert tasksToCreate;
                System.debug('Created ' + tasksToCreate.size() + ' notification tasks');
            } catch(Exception e) {
                System.debug('Error creating tasks: ' + e.getMessage());
            }
        }
        
        // Send email notifications (optional - can be disabled)
        if(!userIdsToNotify.isEmpty()) {
            sendEmailNotifications(userIdsToNotify, userToPatientInfo, statusChangeReason);
        }
    }
    
    /**
     * @description Send email notifications to care team
     * @param userIds - Users to notify
     * @param userToPatientInfo - Map of user ID to patient info string
     * @param reason - Reason for notification
     */
    private static void sendEmailNotifications(
        List<Id> userIds, 
        Map<Id, String> userToPatientInfo,
        String reason
    ) {
        // Query user emails
        Map<Id, User> users = new Map<Id, User>([
            SELECT Id, Email, FirstName, LastName
            FROM User
            WHERE Id IN :userIds
            AND IsActive = true
        ]);
        
        List<Messaging.SingleEmailMessage> emails = new List<Messaging.SingleEmailMessage>();
        
        for(Id userId : users.keySet()) {
            User u = users.get(userId);
            String patientInfo = userToPatientInfo.get(userId);
            
            Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
            email.setToAddresses(new List<String>{u.Email});
            email.setSubject('Patient Status Update - Action Required');
            email.setPlainTextBody(buildEmailBody(u, patientInfo, reason));
            email.setHtmlBody(buildEmailHtmlBody(u, patientInfo, reason));
            
            emails.add(email);
        }
        
        // Send emails
        if(!emails.isEmpty()) {
            try {
                Messaging.sendEmail(emails);
                System.debug('Sent ' + emails.size() + ' email notifications');
            } catch(Exception e) {
                System.debug('Error sending emails: ' + e.getMessage());
            }
        }
    }
    
    /**
     * @description Build task description for status change
     * @param patient - Patient record
     * @param reason - Reason for change
     * @return String - Formatted description
     */
    private static String buildStatusChangeDescription(Patient__c patient, String reason) {
        return 'Patient Information:\n' +
               '━━━━━━━━━━━━━━━━━━━━━━\n' +
               'Name: ' + patient.First_Name__c + ' ' + patient.Last_Name__c + '\n' +
               'MRN: ' + patient.Medical_Record_Number__c + '\n' +
               'Current Status: ' + patient.Status__c + '\n' +
               'Age: ' + (patient.Age__c != null ? String.valueOf(patient.Age__c) : 'N/A') + '\n' +
               '\n' +
               'Reason: ' + reason + '\n' +
               '\n' +
               'Action Required:\n' +
               'Please review patient record and determine appropriate follow-up care.\n' +
               '\n' +
               'Emergency Contact:\n' +
               'Name: ' + (patient.Emergency_Contact_Name__c != null ? patient.Emergency_Contact_Name__c : 'Not Set') + '\n' +
               'Phone: ' + (patient.Emergency_Contact_Phone__c != null ? patient.Emergency_Contact_Phone__c : 'Not Set');
    }
    
    /**
     * @description Build plain text email body
     * @param user - User receiving email
     * @param patientInfo - Patient information
     * @param reason - Reason for notification
     * @return String - Email body
     */
    private static String buildEmailBody(User user, String patientInfo, String reason) {
        return 'Dear Dr. ' + user.LastName + ',\n\n' +
               'This is an automated notification from HealthCare Plus.\n\n' +
               'Patient: ' + patientInfo + '\n' +
               'Update: ' + reason + '\n\n' +
               'Please log into Salesforce to review the patient record and take appropriate action.\n\n' +
               'Thank you,\n' +
               'HealthCare Plus Patient Management System';
    }
    
    /**
     * @description Build HTML email body
     * @param user - User receiving email
     * @param patientInfo - Patient information
     * @param reason - Reason for notification
     * @return String - HTML email body
     */
    private static String buildEmailHtmlBody(User user, String patientInfo, String reason) {
        return '<html><body style="font-family: Arial, sans-serif;">' +
               '<h2 style="color: #0176d3;">HealthCare Plus - Patient Status Update</h2>' +
               '<p>Dear Dr. ' + user.LastName + ',</p>' +
               '<p>This is an automated notification regarding a patient status change.</p>' +
               '<div style="background-color: #f4f6f9; padding: 15px; border-left: 4px solid #0176d3;">' +
               '<strong>Patient:</strong> ' + patientInfo + '<br>' +
               '<strong>Update:</strong> ' + reason +
               '</div>' +
               '<p>Please log into Salesforce to review the patient record and take appropriate action.</p>' +
               '<p style="color: #666; font-size: 12px;">This is an automated message from HealthCare Plus Patient Management System.</p>' +
               '</body></html>';
    }
    
    /**
     * @description Get task priority based on patient status
     * @param status - Patient status
     * @return String - Task priority (High, Normal, Low)
     */
    private static String getTaskPriority(String status) {
        if(status == 'Critical') {
            return 'High';
        } else if(status == 'Active') {
            return 'Normal';
        } else {
            return 'Low';
        }
    }
    
    /**
     * @description Create notification for compliance violation
     * @param violation - Compliance violation record
     */
    public static void notifyComplianceOfficers(Compliance_Violation__c violation) {
        // Query compliance officers
        List<User> officers = [
            SELECT Id, Email, FirstName, LastName
            FROM User
            WHERE Id IN (
                SELECT AssigneeId
                FROM PermissionSetAssignment
                WHERE PermissionSet.Name = 'Compliance_Officer'
            )
            AND IsActive = true
        ];
        
        if(officers.isEmpty()) {
            System.debug('No compliance officers found to notify');
            return;
        }
        
        List<Messaging.SingleEmailMessage> emails = new List<Messaging.SingleEmailMessage>();
        
        for(User officer : officers) {
            Messaging.SingleEmailMessage email = new Messaging.SingleEmailMessage();
            email.setToAddresses(new List<String>{officer.Email});
            email.setSubject('HIPAA Compliance Violation Alert - ' + violation.Severity__c + ' Severity');
            email.setPlainTextBody(
                'Compliance Officer ' + officer.FirstName + ',\n\n' +
                'A new compliance violation has been detected:\n\n' +
                'Violation Type: ' + violation.Violation_Type__c + '\n' +
                'Severity: ' + violation.Severity__c + '\n' +
                'Description: ' + violation.Description__c + '\n' +
                'Date: ' + violation.Violation_Date__c + '\n\n' +
                'Please review the violation in Salesforce and take appropriate action.\n\n' +
                'HealthCare Plus Compliance System'
            );
            emails.add(email);
        }
        
        try {
            Messaging.sendEmail(emails);
            System.debug('Notified ' + officers.size() + ' compliance officers');
        } catch(Exception e) {
            System.debug('Error notifying compliance officers: ' + e.getMessage());
        }
    }
}