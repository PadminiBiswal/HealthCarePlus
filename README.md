# Healthcare Plus - HIPAA Compliance Patient Management System

A comprehensive HIPAA-compliant patient management system built on Salesforce platform demonstrating enterprise-level healthcare data protection, role-based access controls, and automated compliance enforcement.

## 📋 Table of Contents
- [Overview](#overview)
- [Key Features](#key-features)
- [Architecture](#architecture)
- [Technical Components](#technical-components)
- [Security Model](#security-model)
- [Installation](#installation)
- [Configuration](#configuration)
- [Usage](#usage)
- [Demo Scenarios](#demo-scenarios)
- [Known Issues & Solutions](#known-issues--solutions)
- [Contributing](#contributing)
- [License](#license)

## 🎯 Overview

Healthcare Plus is a demonstration project showcasing how to implement HIPAA compliance requirements in Salesforce. The system automatically enforces data protection rules, manages patient lifecycle through controlled status transitions, provides request-based access to sensitive fields, and maintains comprehensive audit trails for regulatory compliance.

**Built With:**
- Salesforce Platform (API Version 60.0)
- Apex (Triggers, Classes, Services)
- Lightning Web Components (LWC)
- SFDX/VS Code

**Target Audience:**
- Salesforce Developers learning healthcare compliance
- Organizations evaluating Salesforce for healthcare use cases
- Technical teams needing HIPAA compliance reference implementation

## ✨ Key Features

### 1. Role-Based Access Control
- **Healthcare Staff**: Limited clinical data access, no administrative field visibility
- **Physicians**: Full clinical access, request-based administrative access
- **Compliance Officers**: Full audit visibility, access request approval authority

### 2. Sensitive Field Protection
- Automatic blocking of unauthorized SSN, MRN, Insurance data access
- Request-based workflow for temporary field access (1 hour to 7 days)
- Time-limited access with automatic expiration
- Complete violation logging

### 3. Patient Status Lifecycle Management
- Controlled status transitions: New → Active → Inactive → Archived
- Automatic validation preventing invalid status changes
- Cascading actions (appointment cancellation, notifications)
- Status change audit trail

### 4. Comprehensive Audit Trail
- Automatic logging of all data access and modifications
- Field-level change tracking (old value → new value)
- Filter by patient, field, date range, change type, access level
- CSV export for compliance reporting

### 5. Compliance Monitoring Dashboard
- Real-time metrics: total logs, violations, access patterns
- Recent violation alerts
- Unique user activity tracking
- Restricted vs. standard access statistics

## 🏗️ Architecture

### Trigger Framework
```
User Action (DML on Patient__c)
    ↓
PatientTrigger.trigger
    ↓
PatientTriggerHandler.cls (Router)
    ↓
PatientTriggerHelper.cls (Business Logic)
    ↓
Service Classes (ComplianceService, AuditLogService, NotificationService)
    ↓
Database Operations (Audit Logs, Violations, Notifications)
```

### Design Patterns
- **Trigger Handler Pattern**: Single trigger per object, delegated to handler/helper
- **Service Layer Pattern**: Reusable business logic in service classes
- **Buffer-Flush Pattern**: Buffer violations in before-trigger, flush in after-trigger
- **Bulkification**: All operations support bulk (200 records)

### Key Design Decisions
- **WITH SECURITY_ENFORCED**: Declarative field-level security in SOQL
- **JSON Clone Pattern**: Handle Salesforce proxy objects in LWC
- **Try-Catch on Statistics**: Prevent heavy queries from breaking main functionality
- **Validation Rules + Code**: Complex business rules in code, simple checks declaratively

## 🔧 Technical Components

### Custom Objects
- **Patient__c**: Core patient data with clinical and administrative fields
- **Audit_Log__c**: Complete change history with field-level tracking
- **Sensitive_Field_Access_Request__c**: Access request workflow records
- **Compliance_Violation__c**: Unauthorized access attempt logs
- **Appointment__c**: Patient appointments (related to status transitions)

### Apex Classes

#### Trigger Infrastructure
- `PatientTrigger.trigger` - Entry point for Patient__c DML
- `PatientTriggerHandler.cls` - Routes to helper methods
- `PatientTriggerHelper.cls` - Business logic orchestration
- `TriggerHandler.cls` - Generic bypass utility
- `TriggerSettings.cls` - Custom setting wrapper

#### Service Classes
- `ComplianceService.cls` - HIPAA validation, violation buffering/flushing
- `AuditLogService.cls` - Audit log creation
- `NotificationService.cls` - Email/task notifications
- `EHRSyncService.cls` - External system integration (mock)

#### Controllers
- `SensitiveFieldAccessController.cls` - Access request workflow
- `AuditTrailController.cls` - Audit log search/export
- `ComplianceDashboardController.cls` - Compliance metrics
- `PatientListSecurityController.cls` - List view security
- `PatientStatusWizardController.cls` - Status transition UI

### Lightning Web Components

| Component | Purpose |
|-----------|---------|
| `sensitiveFieldAccessRequest` | Submit/approve access requests |
| `auditTrailViewer` | Search/filter/export audit logs |
| `complianceDashboard` | Real-time compliance metrics |
| `patientStatusWizard` | Guided status transitions |
| `patientListSecurity` | Permission-based list actions |

### Permission Sets & Profiles

**Permission Set:**
- `Clinical_Data_Access` - Grants SSN/MRN/Insurance field access

**Profiles:**
- `System Administrator` - Full access
- `Healthcare Staff` - Clinical data only, no sensitive fields
- `Compliance Officer` - Full audit visibility, approval authority

### Custom Settings
- `Trigger_Setting__c` (Hierarchy) - Feature flags for compliance monitoring, audit logging, EHR sync

## 🔒 Security Model

### Field-Level Security Matrix

| Field | Healthcare Staff | Physician | Compliance Officer |
|-------|------------------|-----------|-------------------|
| First/Last Name | ✓ Read/Edit | ✓ Read/Edit | ✓ Read/Edit |
| Date of Birth | ✓ Read/Edit | ✓ Read/Edit | ✓ Read/Edit |
| Clinical Data | ✓ Read/Edit | ✓ Read/Edit | ✓ Read/Edit |
| SSN | ✗ No Access | Request Required | ✓ Read/Edit |
| MRN | ✗ No Access | Request Required | ✓ Read/Edit |
| Insurance | ✗ No Access | Request Required | ✓ Read/Edit |

### Status Transition Rules

| From → To | Valid? | Notes |
|-----------|--------|-------|
| New → Active | ✓ | Patient activated |
| New → Inactive | ✗ | Must activate first |
| New → Archived | ✗ | Must activate first |
| Active → Inactive | ✓ | Patient discharged |
| Active → Archived | ✗ | Must inactivate first |
| Inactive → Active | ✓ | Patient returns |
| Inactive → Archived | ✓ | Permanent archive |
| Archived → Any | ✗ | Permanent state |

## 📦 Installation

### Prerequisites
- Salesforce Developer Edition org (free)
- VS Code with Salesforce Extensions
- SFDX CLI
- Git

### Steps

1. **Clone Repository**
```bash
git clone https://github.com/yourusername/healthcare-plus.git
cd healthcare-plus
```

2. **Authorize Dev Org**
```bash
sfdx auth:web:login -a DevOrg
```

3. **Deploy Metadata**
```bash
sfdx force:source:deploy -p force-app/main/default -u DevOrg
```

4. **Assign Permission Sets**
```bash
sfdx force:user:permset:assign -n Clinical_Data_Access -u DevOrg
```

5. **Configure Custom Settings**
- Navigate to Setup → Custom Settings → Trigger Settings
- Click Manage
- Click New (for Hierarchy)
- Enable: Compliance Monitoring, Audit Logging
- Save

6. **Create Test Users**
```bash
# Healthcare Staff
sfdx force:user:create -a HealthcareStaff username=test.physician@yourorg.com email=test@example.com profileName="Healthcare Staff"

# Compliance Officer
sfdx force:user:create -a ComplianceOfficer username=compliance.officer@yourorg.com email=compliance@example.com profileName="Compliance Officer"
```

7. **Load Sample Data** (Optional)
```bash
sfdx force:data:tree:import -p data/sample-data-plan.json
```

## ⚙️ Configuration

### Post-Installation Setup

1. **Profile Configuration**
   - Setup → Profiles → Healthcare Staff
   - Enable Apex Class Access: `SensitiveFieldAccessController`
   - Tab Settings: Hide "Audit Trail Viewer", "Compliance Dashboard"

2. **Lightning App Setup**
   - App Manager → Healthcare Plus → Edit
   - Add navigation items in order: Home, Patients, Request For Sensitive Field Access, Audit Trail Viewer, Compliance Dashboard

3. **Field-Level Security**
   - Object Manager → Patient → Fields
   - SSN__c → Set Field-Level Security:
     - Healthcare Staff: No read, No edit
     - Compliance Officer: Read, Edit
   - Repeat for Medical_Record_Number__c, Policy_Number__c

4. **Custom Permission Assignment**
   - Permission Sets → Clinical_Data_Access
   - Assign to Physicians and Compliance Officers only

## 📖 Usage

### End-to-End Demo Scenario

#### Scenario 1: Unauthorized Access Attempt

**As Healthcare Staff:**
1. Navigate to Patients tab
2. Open patient "Rachel Martinez"
3. Click Edit
4. Attempt to modify SSN field
5. Click Save

**Expected Result:**
- Save succeeds but SSN remains unchanged (reverted)
- Compliance_Violation__c record created
- Audit_Log__c entry with Access_Level__c = "Restricted"

#### Scenario 2: Access Request Workflow

**As Healthcare Staff (Requestor):**
1. Navigate to "Request For Sensitive Field Access" tab
2. Search patient "Rachel" by name
3. Select patient from results
4. Select Field: "SSN__c"
5. Select Duration: "4 Hours"
6. Enter Reason: "Insurance verification for claim processing"
7. Click Submit

**As Compliance Officer (Approver):**
1. Navigate to "Request For Sensitive Field Access" tab
2. Click "Pending Approvals" button
3. Review request details
4. Click "Approve"

**As Healthcare Staff (Access Granted):**
1. Navigate to patient "Rachel Martinez"
2. Click Edit
3. Modify SSN field
4. Click Save
5. Success - field updated
6. Wait 4 hours
7. Attempt to modify SSN again
8. Access denied - request expired

#### Scenario 3: Status Transition

**Invalid Transition:**
1. Open patient with Status = "Active"
2. Change Status to "Archived"
3. Click Save
4. Error: "Invalid status transition from Active to Archived. Patient must be set to Inactive before archiving."

**Valid Transition:**
1. Change Status from "Active" to "Inactive"
2. Click Save
3. Success - related appointments cancelled, care team notified

### Audit Trail Viewer

1. Navigate to "Audit Trail Viewer" tab
2. Filter by:
   - Patient Name: "Rachel"
   - Field Changed: "SSN__c"
   - Date Range: Last 7 days
   - Access Level: "Restricted"
3. Click Search
4. View results in datatable
5. Click "Export to CSV" for compliance reporting
6. Click row action "View Details" for full audit record

### Compliance Dashboard

1. Navigate to "Compliance Dashboard" tab
2. View metrics:
   - Total Audit Logs
   - Restricted Access Attempts
   - Standard Access
   - Unique Users Accessing Data
3. Review recent violations
4. Analyze access patterns

## 🎬 Demo Scenarios

### Complete User Journey
```
Healthcare Staff Login
    ↓
Search Patient "Rachel Martinez" (by name only - MRN hidden)
    ↓
Attempt to Edit SSN → BLOCKED & LOGGED
    ↓
Submit Access Request (Field: SSN, Duration: 4h, Reason: Insurance verification)
    ↓
Compliance Officer Receives Notification
    ↓
Compliance Officer Reviews & Approves
    ↓
Healthcare Staff Receives Approval Notification
    ↓
Healthcare Staff Edits SSN → SUCCESS (with audit log)
    ↓
4 Hours Pass - Access Expires
    ↓
Attempt to Edit SSN Again → BLOCKED & LOGGED
    ↓
Compliance Officer Views Complete Audit Trail
```

### Status Lifecycle Demo
```
Patient Created (Status: New)
    ↓
Attempt: New → Archived → INVALID (must activate first)
    ↓
Change: New → Active → SUCCESS
    ↓
Attempt: Active → Archived → INVALID (must inactivate first)
    ↓
Change: Active → Inactive → SUCCESS
    - Appointments cancelled
    - Care team notified
    - Audit log created
    ↓
Change: Inactive → Archived → SUCCESS
    ↓
Attempt: Archived → Active → INVALID (archived is permanent)
```

## 🐛 Known Issues & Solutions

### Issue 1: LWC Spread Operator Error
**Problem:** JavaScript errors when using spread operator on cacheable @wire results
**Solution:** Use `JSON.parse(JSON.stringify(object))` to clone before manipulation

### Issue 2: DML in Before Trigger
**Problem:** "DML currently not allowed" exception
**Solution:** Buffer violations in static list, flush in after-trigger

### Issue 3: Missing Apex Class Access
**Problem:** "You do not have access to the Apex class" error
**Solution:** Add Apex class to profile's "Enabled Apex Class Access"

### Issue 4: Field-Level Security Query Exception
**Problem:** Query fails when user lacks field access
**Solution:** Use `WITH SECURITY_ENFORCED` in SOQL

### Issue 5: Governor Limit - Too Many SOQL Queries
**Problem:** Bulk operations hit 100 SOQL query limit
**Solution:** Query once outside loop, use Map for lookups

### Issue 6: Heavy Statistics Queries Timeout
**Problem:** Audit statistics queries hit governor limits
**Solution:** Wrap in try-catch, use aggregate queries, add LIMIT clauses

## 📊 Technical Metrics

- **Apex Classes:** 14
- **Triggers:** 1
- **Lightning Web Components:** 5
- **Custom Objects:** 5
- **Permission Sets:** 1
- **Profiles:** 2 (custom)
- **Test Coverage:** Manual testing performed
- **Governor Limit Compliance:** Supports bulk operations (200 records)
- **Code Lines:** ~3,500 (Apex + LWC)

## 🔮 Future Enhancements

- [ ] Apex Test Classes (target 85%+ coverage)
- [ ] Real EHR Integration (REST/SOAP callouts)
- [ ] Advanced Analytics Dashboard (Einstein)
- [ ] Mobile App (Salesforce Mobile SDK)
- [ ] Automated Access Expiry Reminders (Scheduled Apex)
- [ ] ML-Based Anomaly Detection (suspicious access patterns)
- [ ] Multi-Language Support (Custom Labels)
- [ ] Document Upload/Management (Files/ContentVersion)

## 🤝 Contributing

This is a demonstration project for learning purposes. However, contributions are welcome:

1. Fork the repository
2. Create feature branch (`git checkout -b feature/AmazingFeature`)
3. Commit changes (`git commit -m 'Add some AmazingFeature'`)
4. Push to branch (`git push origin feature/AmazingFeature`)
5. Open Pull Request

## 📝 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## 👤 Author

**Your Name**
- Email: biswalpadmi199888@gmail.com
- LinkedIn: [Padmini Biswal](https://www.linkedin.com/in/padmini-biswal-14549118a/)
- GitHub: [@PadminiBiswal](https://github.com/PadminiBiswal)

## 🙏 Acknowledgments

- Salesforce Trailhead for learning resources
- Salesforce Developer Community
- HIPAA compliance guidelines and best practices
- Trigger framework patterns from Salesforce architects

## 📞 Support

For questions or issues:
- Open an issue on GitHub
- Email: biswalpadmi199888@gmail.com
- LinkedIn: https://www.linkedin.com/in/padmini-biswal-14549118a/

---

**Disclaimer:** This is a demonstration project for educational purposes. It showcases HIPAA compliance concepts but should undergo thorough security review, testing, and legal validation before use in production healthcare environments.

**Version:** 1.0.0  
**Last Updated:** December 2024  
**Salesforce API Version:** 60.0