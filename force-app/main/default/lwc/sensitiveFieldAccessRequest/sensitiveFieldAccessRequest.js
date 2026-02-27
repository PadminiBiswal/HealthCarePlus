import { LightningElement, track, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import searchPatients from '@salesforce/apex/SensitiveFieldAccessController.searchPatients';
import createAccessRequest from '@salesforce/apex/SensitiveFieldAccessController.createAccessRequest';
import getFieldNamePicklistValues from '@salesforce/apex/SensitiveFieldAccessController.getFieldNamePicklistValues';
import getPendingRequests from '@salesforce/apex/SensitiveFieldAccessController.getPendingRequests';
import getProcessedRequests from '@salesforce/apex/SensitiveFieldAccessController.getProcessedRequests';
import approveRequest from '@salesforce/apex/SensitiveFieldAccessController.approveRequest';
import denyRequest from '@salesforce/apex/SensitiveFieldAccessController.denyRequest';
import checkUserPermissions from '@salesforce/apex/SensitiveFieldAccessController.checkUserPermissions';

export default class SensitiveFieldAccessRequest extends LightningElement {
    // Tab Management
    @track currentTab = 'request';
    @track isAdmin = false;
    @track isLoading = false;

    // Request Form Variables
    @track patientSearchKey = '';
    @track patientResults = [];
    @track showPatientResults = false;
    @track selectedPatient = null;
    @track selectedField = '';
    @track selectedDuration = '';
    @track accessReason = '';

    // Approval Dashboard Variables
    @track pendingRequests = [];
    @track processedRequests = [];
    
    // Wired Apex Results (for refresh)
    wiredPendingRequestsResult;
    wiredProcessedRequestsResult;

    // Field Options (populated from server picklist values)
    fieldOptions = [];

    // Duration Options
    durationOptions = [
        { label: '1 Hour', value: '1' },
        { label: '4 Hours', value: '4' },
        { label: '8 Hours', value: '8' },
        { label: '24 Hours', value: '24' },
        { label: '7 Days', value: '168' }
    ];

    // Status Badge Map
    statusBadgeMap = {
        'New': 'badge-new',
        'Active': 'badge-active',
        'Inactive': 'badge-inactive',
        'Archived': 'badge-archived'
    };

    // Processed Requests Table Columns
    processedColumns = [
        { label: 'Patient', fieldName: 'patientName', type: 'text' },
        { label: 'Field', fieldName: 'Field_Name__c', type: 'text' },
        { label: 'Requested By', fieldName: 'requestedByName', type: 'text' },
        { label: 'Status', fieldName: 'Status__c', type: 'text' },
        { label: 'Processed Date', fieldName: 'processedDate', type: 'date' },
        { label: 'Processed By', fieldName: 'processedByName', type: 'text' }
    ];

    // Lifecycle Hooks
    connectedCallback() {
        this.checkPermissions();
        this.loadFieldPicklistValues();
    }

    loadFieldPicklistValues() {
        getFieldNamePicklistValues()
            .then(result => {
                if (result && result.length > 0) {
                    this.fieldOptions = result.map(r => ({ label: r.label, value: r.value }));
                }
            })
            .catch(error => {
                console.error('Error loading field picklist values:', error);
            });
    }

    // Check if user has HIPAA Admin permissions
    checkPermissions() {
        checkUserPermissions()
            .then(result => {
                this.isAdmin = result;
            })
            .catch(error => {
                console.error('Error checking permissions:', error);
            });
    }

    // Wire Pending Requests
    
    @wire(getPendingRequests)
    wiredPendingRequests(result) {
        this.wiredPendingRequestsResult = result;
        if (result.data) {
            this.pendingRequests = result.data.map(request => {
                return {
                    Id: request.Id,
                    Patient__c: request.Patient__c,
                    Field_Name__c: request.Field_Name__c,
                    Duration_Hours__c: request.Duration_Hours__c,
                    Reason__c: request.Reason__c,
                    Status__c: request.Status__c,
                    Requested_By__c: request.Requested_By__c,
                    CreatedDate: request.CreatedDate,
                    Patient__r: request.Patient__r,
                    Requested_By__r: request.Requested_By__r,
                    patientName: request.Patient__r ? request.Patient__r.First_Name__c + ' ' + request.Patient__r.Last_Name__c : 'N/A',
                    requestedByName: request.Requested_By__r ? request.Requested_By__r.Name : 'N/A',
                    fieldLabel: this.getFieldLabel(request.Field_Name__c),
                    durationLabel: this.getDurationLabel(request.Duration_Hours__c),
                    requestedDate: this.formatDate(request.CreatedDate)
                };
            });
        } else if (result.error) {
            console.error('Error loading pending requests:', result.error);
            this.showToast('Error', 'Error loading pending requests', 'error');
        }
    }

    // Wire Processed Requests
    @wire(getProcessedRequests)
    wiredProcessedRequests(result) {
        this.wiredProcessedRequestsResult = result;
        if (result.data) {
            this.processedRequests = result.data.map(request => {
                return {
                    Id: request.Id,
                    Patient__c: request.Patient__c,
                    Field_Name__c: request.Field_Name__c,
                    Status__c: request.Status__c,
                    Approved_By__c: request.Approved_By__c,
                    Approved_Date__c: request.Approved_Date__c,
                    LastModifiedDate: request.LastModifiedDate,
                    Patient__r: request.Patient__r,
                    Requested_By__r: request.Requested_By__r,
                    Approved_By__r: request.Approved_By__r,
                    patientName: request.Patient__r ? request.Patient__r.First_Name__c + ' ' + request.Patient__r.Last_Name__c : 'N/A',
                    requestedByName: request.Requested_By__r ? request.Requested_By__r.Name : 'N/A',
                    processedByName: request.Approved_By__r ? request.Approved_By__r.Name : 'N/A',
                    processedDate: request.Approved_Date__c || request.LastModifiedDate
                };
            });
        } else if (result.error) {
            console.error('Error loading processed requests:', result.error);
            this.showToast('Error', 'Error loading processed requests', 'error');
        }
    }
    
    // Event Handlers - Tabs
    handleRequestTab() {
        this.currentTab = 'request';
    }

    handleApprovalTab() {
        this.currentTab = 'approval';
        this.refreshApprovalData();
    }

    // Event Handlers - Request Form
    handlePatientSearch(event) {
        this.patientSearchKey = event.target.value;
        
        if (this.patientSearchKey.length >= 2) {
            this.performPatientSearch();
        } else {
            this.patientResults = [];
            this.showPatientResults = false;
        }
    }

    handlePatientSelect(event) {
        const patientId = event.currentTarget.dataset.patientId;
        const patient = this.patientResults.find(p => p.Id === patientId);
        this.selectedPatient = patient;
        this.showPatientResults = false;
        this.patientSearchKey = '';
    }

    handleFieldChange(event) {
        this.selectedField = event.detail.value;
    }

    handleDurationChange(event) {
        this.selectedDuration = event.detail.value;
    }

    handleReasonChange(event) {
        this.accessReason = event.target.value;
    }

    handleClear() {
        this.selectedPatient = null;
        this.selectedField = '';
        this.selectedDuration = '';
        this.accessReason = '';
        this.patientSearchKey = '';
        this.patientResults = [];
        this.showPatientResults = false;
    }

    handleSubmitRequest() {
        if (!this.validateRequest()) {
            return;
        }

        this.isLoading = true;

        createAccessRequest({
            patientId: this.selectedPatient.Id,
            fieldName: this.selectedField,
            durationHours: parseInt(this.selectedDuration),
            reason: this.accessReason
        })
            .then(() => {
                this.showToast('Success', 'Access request submitted successfully', 'success');
                this.handleClear();
                this.isLoading = false;
            })
            .catch(error => {
                // Robust error extraction for different error shapes
                let errMsg = 'Error submitting request';
                try {
                    if (error && error.body) {
                        if (error.body.message) errMsg = error.body.message;
                        else if (error.body.pageErrors && error.body.pageErrors.length) errMsg = error.body.pageErrors[0].message;
                        else if (error.body.output && error.body.output.errors && error.body.output.errors.length) errMsg = error.body.output.errors[0].message;
                        else if (typeof error.body === 'string') errMsg = error.body;
                    } else if (error && error.message) {
                        errMsg = error.message;
                    } else {
                        errMsg = JSON.stringify(error);
                    }
                } catch (e) {
                    // fallback
                    errMsg = error && error.message ? error.message : 'Unknown error';
                }

                this.showToast('Error', errMsg, 'error');
                this.isLoading = false;
                // Log full error for debugging
                console.error('CreateAccessRequest error (detailed):', error);
            });
    }

    // Event Handlers - Approval Dashboard
    handleApprove(event) {
        const requestId = event.currentTarget.dataset.requestId;
        this.processApproval(requestId, true);
    }

    handleDeny(event) {
        const requestId = event.currentTarget.dataset.requestId;
        this.processApproval(requestId, false);
    }

    processApproval(requestId, isApproved) {
        this.isLoading = true;

        const approvalMethod = isApproved ? approveRequest : denyRequest;
        
        approvalMethod({ requestId: requestId })
            .then(() => {
                const action = isApproved ? 'approved' : 'denied';
                this.showToast('Success', `Access request ${action} successfully`, 'success');
                this.refreshApprovalData();
                this.isLoading = false;
            })
            .catch(error => {
                this.showToast('Error', error.body?.message || 'Error processing request', 'error');
                this.isLoading = false;
                console.error(error);
            });
    }

    // Helper Methods
    performPatientSearch() {
        searchPatients({ searchKey: this.patientSearchKey })
            .then(result => {
                if (result && result.length > 0) {
                    this.patientResults = result.map(patient => {
                        const patientCopy = JSON.parse(JSON.stringify(patient)); // Quick fix to avoid mutating original
                        return {
                            ...patientCopy,
                            statusBadgeClass: this.statusBadgeMap[patient.Status__c] || ''
                        };
                    });
                    this.showPatientResults = true;
                } else {
                    this.patientResults = [];
                    this.showPatientResults = false;
                }
            })
            .catch(error => {
                this.showToast('Error', 'Error searching patients', 'error');
                console.error('Full error object:', JSON.stringify(error));
            });
    }

    validateRequest() {
        if (!this.selectedPatient) {
            this.showToast('Error', 'Please select a patient', 'error');
            return false;
        }
        if (!this.selectedField) {
            this.showToast('Error', 'Please select a sensitive field', 'error');
            return false;
        }
        if (!this.selectedDuration) {
            this.showToast('Error', 'Please select access duration', 'error');
            return false;
        }
        if (!this.accessReason || this.accessReason.trim().length < 10) {
            this.showToast('Error', 'Please provide a detailed reason (minimum 10 characters)', 'error');
            return false;
        }
        return true;
    }

    refreshApprovalData() {
        return Promise.all([
            refreshApex(this.wiredPendingRequestsResult),
            refreshApex(this.wiredProcessedRequestsResult)
        ]);
    }

    getFieldLabel(fieldApiName) {
        const field = this.fieldOptions.find(f => f.value === fieldApiName);
        return field ? field.label : fieldApiName;
    }

    getDurationLabel(hours) {
        const duration = this.durationOptions.find(d => parseInt(d.value) === hours);
        return duration ? duration.label : `${hours} hours`;
    }

    formatDate(dateString) {
        if (!dateString) return '';
        const date = new Date(dateString);
        return date.toLocaleDateString() + ' ' + date.toLocaleTimeString();
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    // Computed Properties
    get isRequestTab() {
        return this.currentTab === 'request';
    }

    get isApprovalTab() {
        return this.currentTab === 'approval';
    }

    get isNotAdmin() {
        return !this.isAdmin;
    }

    get requestTabVariant() {
        return this.currentTab === 'request' ? 'brand' : 'neutral';
    }

    get approvalTabVariant() {
        return this.currentTab === 'approval' ? 'brand' : 'neutral';
    }

    get isSubmitDisabled() {
        return !this.selectedPatient || !this.selectedField || !this.selectedDuration || !this.accessReason;
    }

    get hasPendingRequests() {
        return this.pendingRequests && this.pendingRequests.length > 0;
    }

    get hasProcessedRequests() {
        return this.processedRequests && this.processedRequests.length > 0;
    }
}