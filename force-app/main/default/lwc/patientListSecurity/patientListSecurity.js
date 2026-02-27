import { LightningElement, track, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import getPatientSecurityData from '@salesforce/apex/PatientListSecurityController.getPatientSecurityData';

export default class PatientListSecurity extends NavigationMixin(LightningElement) {
    @track patients = [];
    @track filteredPatients = [];
    @track isLoading = false;
    @track searchKey = '';
    @track selectedFilter = 'all';
    @track selectedStatusFilter = 'all';

    // Wired data
    wiredPatientsResult;

    // Statistics
    @track lockedCount = 0;
    @track violationsCount = 0;
    @track requestsCount = 0;
    @track cleanCount = 0;
    @track totalPatients = 0;

    // Filter options
    filterOptions = [
        { label: 'All Patients', value: 'all' },
        { label: '🔒 Locked Patients', value: 'locked' },
        { label: '⚠️ With Violations', value: 'violations' },
        { label: '🔔 Pending Requests', value: 'requests' },
        { label: '✅ Clean Patients', value: 'clean' }
    ];

    statusFilterOptions = [
        { label: 'All Statuses', value: 'all' },
        { label: 'New', value: 'New' },
        { label: 'Active', value: 'Active' },
        { label: 'Inactive', value: 'Inactive' },
        { label: 'Archived', value: 'Archived' }
    ];

    // Status badge map
    statusBadgeMap = {
        'New': 'badge-new',
        'Active': 'badge-active',
        'Inactive': 'badge-inactive',
        'Archived': 'badge-archived'
    };

    // Wire patient security data
    @wire(getPatientSecurityData)
    wiredPatients(result) {
        this.wiredPatientsResult = result;
        this.isLoading = true;

        if (result.data) {
            this.patients = result.data.map(patient => {
                return this.enhancePatientData(patient);
            });
            
            this.calculateStatistics();
            this.applyFilters();
            this.isLoading = false;
        } else if (result.error) {
            this.showToast('Error', 'Error loading patient data: ' + this.getErrorMessage(result.error), 'error');
            this.isLoading = false;
            console.error(result.error);
        }
    }

    // Enhance patient data with computed properties
    enhancePatientData(patient) {
        const violationCount = patient.violationCount || 0;
        const requestCount = patient.requestCount || 0;
        const isLocked = violationCount > 0;
        const hasViolations = violationCount > 0;
        const hasPendingRequests = requestCount > 0;
        const isClean = !isLocked && !hasViolations && !hasPendingRequests;

        // Build issues summary
        let issuesSummary = '';
        const issues = [];
        if (violationCount > 0) {
            issues.push(`${violationCount} violation${violationCount > 1 ? 's' : ''}`);
        }
        if (requestCount > 0) {
            issues.push(`${requestCount} request${requestCount > 1 ? 's' : ''}`);
        }
        issuesSummary = issues.join(', ');

        // Determine row class
        let rowClass = 'patient-row';
        if (isLocked) {
            rowClass += ' row-locked';
        } else if (hasViolations) {
            rowClass += ' row-violations';
        } else if (hasPendingRequests) {
            rowClass += ' row-requests';
        }

        return {
            ...patient,
            fullName: `${patient.First_Name__c} ${patient.Last_Name__c}`,
            statusBadgeClass: this.statusBadgeMap[patient.Status__c] || '',
            isLocked,
            hasViolations,
            hasPendingRequests,
            isClean,
            issuesSummary,
            rowClass,
            violationCount,
            requestCount
        };
    }

    // Calculate statistics
    calculateStatistics() {
        this.totalPatients = this.patients.length;
        this.lockedCount = this.patients.filter(p => p.isLocked).length;
        this.violationsCount = this.patients.filter(p => p.hasViolations).length;
        this.requestsCount = this.patients.filter(p => p.hasPendingRequests).length;
        this.cleanCount = this.patients.filter(p => p.isClean).length;
    }

    // Apply filters
    applyFilters() {
        let filtered = [...this.patients];

        // Apply security filter
        if (this.selectedFilter !== 'all') {
            filtered = filtered.filter(patient => {
                switch(this.selectedFilter) {
                    case 'locked':
                        return patient.isLocked;
                    case 'violations':
                        return patient.hasViolations;
                    case 'requests':
                        return patient.hasPendingRequests;
                    case 'clean':
                        return patient.isClean;
                    default:
                        return true;
                }
            });
        }

        // Apply status filter
        if (this.selectedStatusFilter !== 'all') {
            filtered = filtered.filter(patient => patient.Status__c === this.selectedStatusFilter);
        }

        // Apply search filter
        if (this.searchKey && this.searchKey.length >= 2) {
            const searchLower = this.searchKey.toLowerCase();
            filtered = filtered.filter(patient => {
                return patient.fullName.toLowerCase().includes(searchLower) ||
                       patient.Medical_Record_Number__c.toLowerCase().includes(searchLower);
            });
        }

        this.filteredPatients = filtered;
    }

    // Event Handlers - Filters
    handleFilterChange(event) {
        this.selectedFilter = event.detail.value;
        this.applyFilters();
    }

    handleStatusFilterChange(event) {
        this.selectedStatusFilter = event.detail.value;
        this.applyFilters();
    }

    handleSearch(event) {
        this.searchKey = event.target.value;
        this.applyFilters();
    }

    // Event Handlers - Statistics Cards
    handleFilterLocked() {
        this.selectedFilter = 'locked';
        this.applyFilters();
    }

    handleFilterViolations() {
        this.selectedFilter = 'violations';
        this.applyFilters();
    }

    handleFilterRequests() {
        this.selectedFilter = 'requests';
        this.applyFilters();
    }

    handleFilterClean() {
        this.selectedFilter = 'clean';
        this.applyFilters();
    }

    // Event Handlers - Actions
    handleViewPatient(event) {
        const patientId = event.currentTarget.dataset.patientId;
        this.navigateToRecord(patientId);
    }

    handleViewViolations(event) {
        const patientId = event.currentTarget.dataset.patientId;
        // Navigate to Compliance Violations filtered by this patient
        this[NavigationMixin.Navigate]({
            type: 'standard__objectPage',
            attributes: {
                objectApiName: 'Compliance_Violation__c',
                actionName: 'list'
            },
            state: {
                filterName: 'Recent'
            }
        });
    }

    handleViewAudit(event) {
        const patientId = event.currentTarget.dataset.patientId;
        // Navigate to patient record with audit trail tab
        this.navigateToRecord(patientId);
    }

    handleRefresh() {
        this.isLoading = true;
        return refreshApex(this.wiredPatientsResult)
            .then(() => {
                this.showToast('Success', 'Patient list refreshed', 'success');
                this.isLoading = false;
            })
            .catch(error => {
                this.showToast('Error', 'Error refreshing data', 'error');
                this.isLoading = false;
                console.error(error);
            });
    }

    // Helper Methods
    navigateToRecord(recordId) {
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: recordId,
                objectApiName: 'Patient__c',
                actionName: 'view'
            }
        });
    }

    getErrorMessage(error) {
        if (error.body && error.body.message) {
            return error.body.message;
        }
        return 'Unknown error';
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    // Computed Properties
    get hasPatients() {
        return this.filteredPatients && this.filteredPatients.length > 0;
    }
}