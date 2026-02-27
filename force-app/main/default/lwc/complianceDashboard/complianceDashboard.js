import { LightningElement, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { NavigationMixin } from 'lightning/navigation';
import getDashboardMetrics from '@salesforce/apex/ComplianceDashboardController.getDashboardMetrics';
import getRecentViolations from '@salesforce/apex/ComplianceDashboardController.getRecentViolations';

export default class ComplianceDashboard extends NavigationMixin(LightningElement) {
    @track metrics = {
        totalViolations: 0,
        openViolations: 0,
        criticalViolations: 0,
        resolvedLast30Days: 0,
        unauthorizedAttempts: 0,
        avgResolutionTime: 0,
        complianceScore: 0
    };

    @track severityData = [];
    @track typeData = [];
    @track recentViolations = [];
    @track criticalAlerts = [];
    @track isLoading = true;
    @track showModal = false;
    @track selectedViolation = null;

    columns = [
        { label: 'Violation Type', fieldName: 'Violation_Type__c', type: 'text' },
        { label: 'Patient', fieldName: 'patientName', type: 'text' },
        { label: 'User', fieldName: 'userName', type: 'text' },
        { 
            label: 'Severity', 
            fieldName: 'Severity__c', 
            type: 'text',
            cellAttributes: { class: { fieldName: 'severityClass' } }
        },
        { label: 'Status', fieldName: 'Status__c', type: 'text' },
        { 
            label: 'Date', 
            fieldName: 'Violation_Date__c', 
            type: 'date',
            typeAttributes: { 
                year: 'numeric', 
                month: 'short', 
                day: '2-digit',
                hour: '2-digit',
                minute: '2-digit'
            }
        },
        {
            type: 'action',
            typeAttributes: { 
                rowActions: [
                    { label: 'View Details', name: 'view_details' },
                    { label: 'View Record', name: 'view_record' }
                ] 
            }
        }
    ];

    connectedCallback() {
        this.loadDashboardData();
    }

    loadDashboardData() {
        this.isLoading = true;

        Promise.all([
            getDashboardMetrics(),
            getRecentViolations()
        ])
        .then(([metricsResult, violationsResult]) => {
            this.processMetrics(metricsResult);
            this.processViolations(violationsResult);
            this.checkCriticalAlerts();
            this.isLoading = false;
        })
        .catch(error => {
            this.isLoading = false;
            this.showToast('Error', 'Error loading dashboard data', 'error');
            console.error(error);
        });
    }

    processMetrics(data) {
        this.metrics = {
            totalViolations: data.totalViolations || 0,
            openViolations: data.openViolations || 0,
            criticalViolations: data.criticalViolations || 0,
            resolvedLast30Days: data.resolvedLast30Days || 0,
            unauthorizedAttempts: data.unauthorizedAttempts || 0,
            avgResolutionTime: data.avgResolutionTime || 0,
            complianceScore: data.complianceScore || 100
        };

        // Process severity breakdown
        if (data.severityBreakdown) {
            const maxCount = Math.max(...Object.values(data.severityBreakdown));
            this.severityData = [
                {
                    label: 'Critical',
                    count: data.severityBreakdown.Critical || 0,
                    barClass: 'severity-bar severity-bar-critical',
                    barStyle: `width: ${this.calculatePercentage(data.severityBreakdown.Critical, maxCount)}%`
                },
                {
                    label: 'High',
                    count: data.severityBreakdown.High || 0,
                    barClass: 'severity-bar severity-bar-high',
                    barStyle: `width: ${this.calculatePercentage(data.severityBreakdown.High, maxCount)}%`
                },
                {
                    label: 'Medium',
                    count: data.severityBreakdown.Medium || 0,
                    barClass: 'severity-bar severity-bar-medium',
                    barStyle: `width: ${this.calculatePercentage(data.severityBreakdown.Medium, maxCount)}%`
                },
                {
                    label: 'Low',
                    count: data.severityBreakdown.Low || 0,
                    barClass: 'severity-bar severity-bar-low',
                    barStyle: `width: ${this.calculatePercentage(data.severityBreakdown.Low, maxCount)}%`
                }
            ];
        }

        // Process type breakdown
        if (data.typeBreakdown) {
            const total = Object.values(data.typeBreakdown).reduce((a, b) => a + b, 0);
            this.typeData = Object.entries(data.typeBreakdown).map(([label, count]) => ({
                label: label,
                count: count,
                percentage: total > 0 ? Math.round((count / total) * 100) : 0
            }));
        }
    }

    processViolations(data) {
        this.recentViolations = data.map(violation => {
            let severityClass = 'badge-neutral';
            
            if (violation.Severity__c === 'Critical') {
                severityClass = 'badge-critical';
            } else if (violation.Severity__c === 'High') {
                severityClass = 'badge-high';
            } else if (violation.Severity__c === 'Medium') {
                severityClass = 'badge-medium';
            } else if (violation.Severity__c === 'Low') {
                severityClass = 'badge-low';
            }

            return {
                ...violation,
                patientName: violation.Patient__r ? violation.Patient__r.Name : 'N/A',
                userName: violation.User__r ? violation.User__r.Name : 'N/A',
                severityClass: severityClass
            };
        });
    }

    checkCriticalAlerts() {
        this.criticalAlerts = [];

        if (this.metrics.criticalViolations > 5) {
            this.criticalAlerts.push(`${this.metrics.criticalViolations} critical violations require immediate attention`);
        }

        if (this.metrics.openViolations > 20) {
            this.criticalAlerts.push(`${this.metrics.openViolations} open violations exceed threshold`);
        }

        if (this.metrics.complianceScore < 70) {
            this.criticalAlerts.push(`Compliance score (${this.metrics.complianceScore}%) is below acceptable threshold`);
        }

        if (this.metrics.unauthorizedAttempts > 10) {
            this.criticalAlerts.push(`${this.metrics.unauthorizedAttempts} unauthorized access attempts detected`);
        }
    }

    calculatePercentage(value, max) {
        if (max === 0) return 0;
        return Math.round((value / max) * 100);
    }

    handleRefresh() {
        this.loadDashboardData();
        this.showToast('Success', 'Dashboard refreshed', 'success');
    }

    handleRowAction(event) {
        const actionName = event.detail.action.name;
        const row = event.detail.row;

        if (actionName === 'view_details') {
            this.selectedViolation = row;
            this.showModal = true;
        } else if (actionName === 'view_record') {
            this.navigateToRecord(row.Id);
        }
    }

    closeModal() {
        this.showModal = false;
        this.selectedViolation = null;
    }

    viewRecord() {
        if (this.selectedViolation) {
            this.navigateToRecord(this.selectedViolation.Id);
            this.closeModal();
        }
    }

    navigateToRecord(recordId) {
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: recordId,
                actionName: 'view'
            }
        });
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    get hasSeverityData() {
        return this.severityData && this.severityData.length > 0;
    }

    get hasTypeData() {
        return this.typeData && this.typeData.length > 0;
    }

    get hasViolations() {
        return this.recentViolations && this.recentViolations.length > 0;
    }

    get hasCriticalAlerts() {
        return this.criticalAlerts && this.criticalAlerts.length > 0;
    }

    get complianceScoreClass() {
        let baseClass = 'metric-card metric-card-score';
        
        if (this.metrics.complianceScore >= 90) {
            return baseClass + ' score-excellent';
        } else if (this.metrics.complianceScore >= 75) {
            return baseClass + ' score-good';
        } else if (this.metrics.complianceScore >= 60) {
            return baseClass + ' score-fair';
        } else {
            return baseClass + ' score-poor';
        }
    }

    get scoreBarStyle() {
        return `width: ${this.metrics.complianceScore}%`;
    }
}