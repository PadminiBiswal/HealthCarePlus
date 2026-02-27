import { LightningElement, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import searchAuditLogs from '@salesforce/apex/AuditTrailController.searchAuditLogs';
import exportAuditLogs from '@salesforce/apex/AuditTrailController.exportAuditLogs';

export default class AuditTrailViewer extends LightningElement {
    @track patientName = '';
    @track mrn = '';
    @track selectedField = '';
    @track selectedChangeType = '';
    @track fromDate = '';
    @track toDate = '';
    @track selectedAccessLevel = '';
    
    @track auditLogs = [];
    @track totalRecords = 0;
    @track pageNumber = 1;
    @track pageSize = 50;
    @track isLoading = false;
    @track showModal = false;
    @track selectedAuditLog = null;

    @track totalAuditLogs = 0;
    @track restrictedAccess = 0;
    @track standardAccess = 0;
    @track uniqueUsers = 0;

    columns = [
        { label: 'Patient', fieldName: 'patientName', type: 'text' },
        { label: 'MRN', fieldName: 'mrn', type: 'text' },
        { label: 'Field Changed', fieldName: 'Field_Changed__c', type: 'text' },
        { label: 'Old Value', fieldName: 'Old_Value__c', type: 'text' },
        { label: 'New Value', fieldName: 'New_Value__c', type: 'text' },
        { label: 'Changed By', fieldName: 'changedByName', type: 'text' },
        { label: 'Change Date', fieldName: 'Changed_Date__c', type: 'date', typeAttributes: { 
            year: 'numeric', month: 'short', day: '2-digit', hour: '2-digit', minute: '2-digit' 
        }},
        { label: 'Change Type', fieldName: 'Change_Type__c', type: 'text' },
        { label: 'Access Level', fieldName: 'Access_Level__c', type: 'text' },
        {
            type: 'action',
            typeAttributes: { rowActions: [{ label: 'View Details', name: 'view_details' }] }
        }
    ];

    fieldOptions = [
        { label: 'All Fields', value: '' },
        { label: 'SSN', value: 'SSN__c' },
        { label: 'Medical Record Number', value: 'Medical_Record_Number__c' },
        { label: 'Status', value: 'Status__c' },
        { label: 'Date of Birth', value: 'Date_of_Birth__c' },
        { label: 'Email', value: 'Email__c' },
        { label: 'Phone', value: 'Phone__c' }
    ];

    changeTypeOptions = [
        { label: 'All Types', value: '' },
        { label: 'Create', value: 'Create' },
        { label: 'Update', value: 'Update' },
        { label: 'Delete', value: 'Delete' },
        { label: 'Access', value: 'Access' }
    ];

    accessLevelOptions = [
        { label: 'All Levels', value: '' },
        { label: 'Restricted', value: 'Restricted' },
        { label: 'Standard', value: 'Standard' }
    ];

    handlePatientNameChange(event) {
        this.patientName = event.target.value;
    }

    handleMrnChange(event) {
        this.mrn = event.target.value;
    }

    handleFieldChange(event) {
        this.selectedField = event.detail.value;
    }

    handleChangeTypeChange(event) {
        this.selectedChangeType = event.detail.value;
    }

    handleFromDateChange(event) {
        this.fromDate = event.target.value;
    }

    handleToDateChange(event) {
        this.toDate = event.target.value;
    }

    handleAccessLevelChange(event) {
        this.selectedAccessLevel = event.detail.value;
    }

    handleSearch() {
        this.pageNumber = 1;
        this.searchAuditLogs();
    }

    handleClear() {
        this.patientName = '';
        this.mrn = '';
        this.selectedField = '';
        this.selectedChangeType = '';
        this.fromDate = '';
        this.toDate = '';
        this.selectedAccessLevel = '';
        this.auditLogs = [];
        this.totalRecords = 0;
    }

    handlePrevious() {
        if (this.pageNumber > 1) {
            this.pageNumber--;
            this.searchAuditLogs();
        }
    }

    handleNext() {
        if (!this.isLastPage) {
            this.pageNumber++;
            this.searchAuditLogs();
        }
    }

    handleRowAction(event) {
        const actionName = event.detail.action.name;
        const row = event.detail.row;

        if (actionName === 'view_details') {
            this.selectedAuditLog = row;
            this.showModal = true;
        }
    }

    closeModal() {
        this.showModal = false;
        this.selectedAuditLog = null;
    }

    searchAuditLogs() {
    this.isLoading = true;

    const params = {
        patientName: this.patientName,
        mrn: this.mrn,
        fieldChanged: this.selectedField,
        changeType: this.selectedChangeType,
        fromDate: this.fromDate,
        toDate: this.toDate,
        accessLevel: this.selectedAccessLevel,
        pageNumber: this.pageNumber,
        pageSize: this.pageSize
        };

    searchAuditLogs(params)
        .then(result => {
            if (result && result.logs) {
                // FIX: Clone the object before using spread operator
                this.auditLogs = result.logs.map(log => {
                    const logCopy = JSON.parse(JSON.stringify(log));
                    return {
                        ...logCopy,
                        patientName: log.Patient__r ? log.Patient__r.Name : '',
                        mrn: log.Patient__r ? log.Patient__r.Medical_Record_Number__c : '',
                        changedByName: log.Changed_By__r ? log.Changed_By__r.Name : ''
                    };
                });
                this.totalRecords = result.totalRecords || 0;
                
                // Update statistics
                this.totalAuditLogs = result.totalRecords || 0;
                this.restrictedAccess = result.restrictedCount || 0;
                this.standardAccess = result.standardCount || 0;
                this.uniqueUsers = result.uniqueUsersCount || 0;
            } else {
                this.auditLogs = [];
                this.totalRecords = 0;
            }
            this.isLoading = false;
        })
        .catch(error => {
            this.isLoading = false;
            // Enhanced error logging
            console.error('Full error object:', JSON.stringify(error));
            console.error('Error body:', error.body);
            this.showToast('Error', error.body?.message || 'Error searching audit logs', 'error');
        });
    }

    handleExport() {
        const params = {
            patientName: this.patientName,
            mrn: this.mrn,
            fieldChanged: this.selectedField,
            changeType: this.selectedChangeType,
            fromDate: this.fromDate,
            toDate: this.toDate,
            accessLevel: this.selectedAccessLevel
        };

        exportAuditLogs(params)
            .then(result => {
                if (result && result.length > 0) {
                    this.downloadCSV(result);
                    this.showToast('Success', 'Audit logs exported successfully', 'success');
                } else {
                    this.showToast('Warning', 'No audit logs to export', 'warning');
                }
            })
            .catch(error => {
                this.showToast('Error', 'Error exporting audit logs', 'error');
                console.error(error);
            });
    }

    downloadCSV(data) {
        const csv = this.convertToCSV(data);
        const blob = new Blob([csv], { type: 'text/csv' });
        const url = window.URL.createObjectURL(blob);
        const a = document.createElement('a');
        a.href = url;
        a.download = 'audit_logs_' + new Date().getTime() + '.csv';
        a.click();
        window.URL.revokeObjectURL(url);
    }

    convertToCSV(data) {
        const headers = ['Patient', 'MRN', 'Field Changed', 'Old Value', 'New Value', 'Changed By', 'Change Date', 'Change Type', 'Access Level'];
        const rows = data.map(log => {
            return [
                log.Patient__r ? log.Patient__r.Name : '',
                log.Patient__r ? log.Patient__r.Medical_Record_Number__c : '',
                log.Field_Changed__c || '',
                log.Old_Value__c || '',
                log.New_Value__c || '',
                log.Changed_By__r ? log.Changed_By__r.Name : '',
                log.Changed_Date__c || '',
                log.Change_Type__c || '',
                log.Access_Level__c || ''
            ].map(value => `"${value}"`).join(',');
        });

        return [headers.join(','), ...rows].join('\n');
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    get hasAuditLogs() {
        return this.auditLogs && this.auditLogs.length > 0;
    }

    get showStats() {
        return this.totalRecords > 0;
    }

    get recordStart() {
        return this.totalRecords > 0 ? (this.pageNumber - 1) * this.pageSize + 1 : 0;
    }

    get recordEnd() {
        const end = this.pageNumber * this.pageSize;
        return end > this.totalRecords ? this.totalRecords : end;
    }

    get isFirstPage() {
        return this.pageNumber === 1;
    }

    get isLastPage() {
        return this.pageNumber * this.pageSize >= this.totalRecords;
    }
}