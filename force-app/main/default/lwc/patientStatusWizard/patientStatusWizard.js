import { LightningElement, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { NavigationMixin } from 'lightning/navigation';
import searchPatients from '@salesforce/apex/PatientStatusWizardController.searchPatients';
import getPatientDetails from '@salesforce/apex/PatientStatusWizardController.getPatientDetails';
import validateStatusChange from '@salesforce/apex/PatientStatusWizardController.validateStatusChange';
import updatePatientStatus from '@salesforce/apex/PatientStatusWizardController.updatePatientStatus';

export default class PatientStatusWizard extends NavigationMixin(LightningElement) {
    @track currentStep = 'step1';
    @track patientSearchKey = '';
    @track patientResults = [];
    @track showPatientResults = false;
    @track showNoPatientResults = false;
    @track selectedPatientId = '';
    @track currentPatient = null;
    @track selectedNewStatus = '';
    @track validStatusOptions = [];
    @track validationResults = {
        hasEmergencyContact: false,
        isValidTransition: false,
        hasFutureAppointments: false,
        emergencyContactMessage: '',
        appointmentsMessage: '',
        notificationMessage: ''
    };
    @track validationWarnings = [];
    @track validationErrors = [];
    @track changeReason = '';
    @track impactItems = [];
    @track isLoading = false;

    // Valid status transitions map
    validTransitions = {
        'New': ['Active'],
        'Active': ['Inactive'],
        'Inactive': ['Archived'],
        'Archived': []
    };

    // Status badge CSS classes (matching your color palette)
    statusBadgeMap = {
        'New': 'badge-new',
        'Active': 'badge-active',
        'Inactive': 'badge-inactive',
        'Archived': 'badge-archived'
    };

    // Event Handlers
    handlePatientSearch(event) {
        this.patientSearchKey = event.target.value;
        
        if (this.patientSearchKey.length >= 2) {
            this.performPatientSearch();
        } else {
            this.patientResults = [];
            this.showPatientResults = false;
            this.showNoPatientResults = false;
        }
    }

    handlePatientSelect(event) {
        const patientId = event.currentTarget.dataset.patientId;
        this.selectedPatientId = patientId;
        this.loadPatientDetails();
    }

    handleStatusChange(event) {
        this.selectedNewStatus = event.detail.value;
    }

    handleReasonChange(event) {
        this.changeReason = event.target.value;
    }

    handlePrevious() {
        const stepMap = {
            'step2': 'step1',
            'step3': 'step2',
            'step4': 'step3'
        };
        this.currentStep = stepMap[this.currentStep];
    }

    handleNext() {
        if (this.currentStep === 'step1' && this.currentPatient) {
            this.loadValidStatusOptions();
            this.currentStep = 'step2';
        } else if (this.currentStep === 'step2' && this.selectedNewStatus) {
            this.performValidation();
        } else if (this.currentStep === 'step3' && !this.hasValidationErrors) {
            this.prepareConfirmation();
            this.currentStep = 'step4';
        }
    }

    handleConfirm() {
        this.saveStatusChange();
    }

    handleCancel() {
        this.resetWizard();
        this.showToast('Cancelled', 'Status change cancelled', 'info');
    }

    handleEditPatient() {
        if (!this.selectedPatientId) {
            this.showToast('Error', 'No patient selected to edit', 'error');
            return;
        }

        // Navigate to the standard record edit page for the selected patient
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: this.selectedPatientId,
                actionName: 'edit'
            }
        });
    }

    // Search and Load Methods
    performPatientSearch() {
        searchPatients({ searchKey: this.patientSearchKey })
            .then(result => {
                if (result && result.length > 0) {
                    this.patientResults = result.map(patient => {
                        return {
                            ...patient,
                            statusBadgeClass: this.statusBadgeMap[patient.Status__c] || ''
                        };
                    });
                    this.showPatientResults = true;
                    this.showNoPatientResults = false;
                } else {
                    this.patientResults = [];
                    this.showPatientResults = false;
                    this.showNoPatientResults = true;
                }
            })
            .catch(error => {
                this.showToast('Error', 'Error searching patients', 'error');
                console.error(error);
            });
    }

    loadPatientDetails() {
        this.isLoading = true;

        getPatientDetails({ patientId: this.selectedPatientId })
            .then(result => {
                this.currentPatient = result;
                this.isLoading = false;
            })
            .catch(error => {
                this.isLoading = false;
                this.showToast('Error', 'Error loading patient details', 'error');
                console.error(error);
            });
    }

    loadValidStatusOptions() {
        const currentStatus = this.currentPatient.Status__c;
        const validStatuses = this.validTransitions[currentStatus] || [];

        this.validStatusOptions = validStatuses.map(status => {
            return {
                label: status,
                value: status
            };
        });

        // Auto-select if only one option
        if (this.validStatusOptions.length === 1) {
            this.selectedNewStatus = this.validStatusOptions[0].value;
        }
    }

    performValidation() {
        this.isLoading = true;
        this.validationWarnings = [];
        this.validationErrors = [];

        validateStatusChange({
            patientId: this.selectedPatientId,
            newStatus: this.selectedNewStatus
        })
            .then(result => {
                this.validationResults = result;

                // Check for errors
                if (!result.hasEmergencyContact && this.selectedNewStatus === 'Active') {
                    this.validationErrors.push('Patient must have emergency contact information to become Active.');
                }

                // Check for warnings
                if (result.hasFutureAppointments && this.selectedNewStatus === 'Inactive') {
                    this.validationWarnings.push(`Patient has ${result.futureAppointmentsCount} future appointments that will be cancelled.`);
                }

                if (this.selectedNewStatus === 'Active' && result.hasPrimaryCarePhysician) {
                    this.validationWarnings.push('Primary care physician will be notified of status change.');
                }

                this.isLoading = false;

                // Always show the validation screen so the user can see warnings/errors
                // and take action. Confirmation is still blocked when there are errors.
                this.currentStep = 'step3';

                // If there are errors or warnings, surface a toast to draw attention
                if (this.hasValidationErrors) {
                    const msg = this.validationErrors.length > 0 ? this.validationErrors.join('; ') : 'Validation failed.';
                    this.showToast('Validation Errors', msg, 'error');
                } else if (this.hasValidationWarnings) {
                    const msg = this.validationWarnings.join('; ');
                    this.showToast('Warnings', msg, 'warning');
                }
            })
            .catch(error => {
                this.isLoading = false;
                this.showToast('Error', 'Error validating status change', 'error');
                console.error(error);
            });
    }

    prepareConfirmation() {
        this.impactItems = [];

        this.impactItems.push(`Update patient status from ${this.currentPatient.Status__c} to ${this.selectedNewStatus}`);
        this.impactItems.push('Create audit log entry for this change');
        this.impactItems.push('Trigger EHR synchronization');

        if (this.validationResults.hasFutureAppointments && this.selectedNewStatus === 'Inactive') {
            this.impactItems.push(`Cancel ${this.validationResults.futureAppointmentsCount} future appointments`);
        }

        if (this.validationResults.hasPrimaryCarePhysician && this.selectedNewStatus === 'Active') {
            this.impactItems.push('Send notification to primary care physician');
        }
    }

    saveStatusChange() {
        this.isLoading = true;

        updatePatientStatus({
            patientId: this.selectedPatientId,
            newStatus: this.selectedNewStatus,
            reason: this.changeReason
        })
            .then(() => {
                this.isLoading = false;
                this.showToast('Success', `Patient status changed to ${this.selectedNewStatus}`, 'success');
                
                // Navigate to patient record
                this[NavigationMixin.Navigate]({
                    type: 'standard__recordPage',
                    attributes: {
                        recordId: this.selectedPatientId,
                        actionName: 'view'
                    }
                });

                this.resetWizard();
            })
            .catch(error => {
                this.isLoading = false;
                const errorMessage = error.body?.message || 'Error updating patient status';
                this.showToast('Error', errorMessage, 'error');
                console.error(error);
            });
    }

    resetWizard() {
        this.currentStep = 'step1';
        this.patientSearchKey = '';
        this.patientResults = [];
        this.showPatientResults = false;
        this.showNoPatientResults = false;
        this.selectedPatientId = '';
        this.currentPatient = null;
        this.selectedNewStatus = '';
        this.validStatusOptions = [];
        this.changeReason = '';
        this.validationWarnings = [];
        this.validationErrors = [];
        this.impactItems = [];
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    // Computed Properties
    get isStep1() { return this.currentStep === 'step1'; }
    get isStep2() { return this.currentStep === 'step2'; }
    get isStep3() { return this.currentStep === 'step3'; }
    get isStep4() { return this.currentStep === 'step4'; }
    get isLastStep() { return this.currentStep === 'step4'; }
    get isPreviousDisabled() { return this.currentStep === 'step1'; }
    
    get isNextDisabled() {
        if (this.currentStep === 'step1') return !this.currentPatient;
        if (this.currentStep === 'step2') return !this.selectedNewStatus;
        if (this.currentStep === 'step3') return this.hasValidationErrors;
        return false;
    }
    
    get isConfirmDisabled() { return this.hasValidationErrors; }
    get hasValidTransitions() { return this.validStatusOptions.length > 0; }
    get hasValidationWarnings() { return this.validationWarnings.length > 0; }
    get hasValidationErrors() { return this.validationErrors.length > 0; }
    get currentStatusLabel() { return this.currentPatient ? this.currentPatient.Status__c : ''; }
    
    get currentStatusClass() {
        if (!this.currentPatient) return '';
        return this.statusBadgeMap[this.currentPatient.Status__c] || '';
    }
    
    get newStatusClass() { 
        return this.statusBadgeMap[this.selectedNewStatus] || ''; 
    }
}