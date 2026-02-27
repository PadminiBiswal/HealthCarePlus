/**
 * @description Abstract base class for all trigger handlers in the org.
 * Provides: Recursion control, context routing, bypass mechanism, and execution order.
 * USAGE: All trigger handlers extend this class
 * Example: public class PatientTriggerHandler extends TriggerHandler { ... }
 * ENTERPRISE PATTERN: This class is reusable for ANY object (Patient, Account, Opportunity, etc.)
 * Once deployed, you never modify this class - just extend it.
 */

public abstract class TriggerHandler {

     // ========== RECURSION CONTROL ==========
    // Tracks which handlers + contexts have already executed to prevent infinite loops
    // Format: "HandlerName:Context" (e.g., "PatientTriggerHandler:beforeInsert")
    private static Set<String> executedHandlers = new Set<String>();

    // ========== BYPASS MECHANISM ==========
   // Allows bypassing specific handlers (useful for data migrations, bulk operations)
    
    private static Set<String> bypassedHandlers = new Set<String>();

    // Copies of trigger context

    // ========== CONTEXT VARIABLES ==========
   
    protected List<SObject> triggerNew;
    protected List<SObject> triggerOld;
    protected Map<Id, SObject> triggerNewMap;
    protected Map<Id, SObject> triggerOldMap;

    protected Boolean isBefore;
    protected Boolean isAfter;
    protected Boolean isInsert;
    protected Boolean isUpdate;
    protected Boolean isDelete;
    protected Boolean isUndelete;
    protected Integer triggerSize;

    // ========== CONSTRUCTOR ==========
    /**
     * @description Constructor automatically sets context variables from Trigger context
     */

    public TriggerHandler() {
        this.triggerNew    = Trigger.new;
        this.triggerOld    = Trigger.old;
        this.triggerNewMap = Trigger.newMap;
        this.triggerOldMap = Trigger.oldMap;

        this.isBefore   = Trigger.isBefore;
        this.isAfter    = Trigger.isAfter;
        this.isInsert   = Trigger.isInsert;
        this.isUpdate   = Trigger.isUpdate;
        this.isDelete   = Trigger.isDelete;
        this.isUndelete = Trigger.isUndelete;
        this.triggerSize = Trigger.size;
    }
    // ========== MAIN EXECUTION METHOD ==========
    /**
     * @description Main entry point - called from trigger
     * Handles recursion control, bypass logic, and context routing
     */

    public void run() {
        String handlerName = getHandlerName();
        
        // Check if this handler is bypassed
        if(bypassedHandlers.contains(handlerName)) {
            System.debug('TriggerHandler: ' + handlerName + ' is bypassed, skipping execution');
            return;
        }
        
        // Build context-specific key for recursion tracking
        String contextKey = handlerName + ':' + getTriggerContext();
        
        // Check for recursion (per context)
        if(executedHandlers.contains(contextKey)) {
            System.debug('TriggerHandler: ' + contextKey + ' already executed, preventing recursion');
            return;
        }
        
        // Mark as executed (per context)
        executedHandlers.add(contextKey);
        
        // Route to appropriate context method
        if(this.isBefore) {
            if(this.isInsert) {
                this.beforeInsert();
            } else if(this.isUpdate) {
                this.beforeUpdate();
            } else if(this.isDelete) {
                this.beforeDelete();
            }
        } else if(this.isAfter) {
            if(this.isInsert) {
                this.afterInsert();
            } else if(this.isUpdate) {
                this.afterUpdate();
            } else if(this.isDelete) {
                this.afterDelete();
            } else if(this.isUndelete) {
                this.afterUndelete();
            }
        }
    }

    // ========== CONTEXT METHODS (Override in child classes) ==========

    // Methods child handlers can override
    protected virtual void beforeInsert() {}
    protected virtual void beforeUpdate()  {}
    protected virtual void beforeDelete()  {}
    protected virtual void afterInsert()   {}
    protected virtual void afterUpdate()   {}
    protected virtual void afterDelete()   {}
    protected virtual void afterUndelete() {}

    // ========== UTILITY METHODS ==========
    /**
     * @description Gets the name of the current handler class
     * @return String - Handler class name (e.g., "PatientTriggerHandler")
     */
    private String getHandlerName() {
        return String.valueOf(this).substring(0, String.valueOf(this).indexOf(':'));
    }

    /**
     * @description Gets the current trigger context as a string
     * @return String - Context name (e.g., "beforeInsert", "afterUpdate")
     */
    private String getTriggerContext() {
        if(this.isBefore && this.isInsert) return 'beforeInsert';
        if(this.isBefore && this.isUpdate) return 'beforeUpdate';
        if(this.isBefore && this.isDelete) return 'beforeDelete';
        if(this.isAfter && this.isInsert) return 'afterInsert';
        if(this.isAfter && this.isUpdate) return 'afterUpdate';
        if(this.isAfter && this.isDelete) return 'afterDelete';
        if(this.isAfter && this.isUndelete) return 'afterUndelete';
        return 'unknown';
    }

    /**
     * @description Bypass a specific handler (useful for data migrations)
     * @param handlerName - Name of handler to bypass (e.g., "PatientTriggerHandler")
     */

    public static void bypass(String handlerName) {
        bypassedHandlers.add(handlerName);
    }

    /**
     * @description Clear bypass for a specific handler
     * @param handlerName - Name of handler to clear bypass
     */

    public static void clearBypass(String handlerName) {
        bypassedHandlers.remove(handlerName);
    }

    /**
     * @description Check if a specific handler is bypassed
     * @param handlerName - Name of handler to check
     * @return Boolean - True if bypassed, false otherwise
     */

    public static Boolean isBypassed(String handlerName) {
        return bypassedHandlers.contains(handlerName);
    }

    /**
     * @description Clear all bypasses (useful in test teardown)
     */

    public static void clearAllBypasses() {
        bypassedHandlers.clear();
    }

   /**
     * @description Reset recursion tracking (useful in tests)
     * WARNING: Use with caution in production
     */ 

    // (Used in tests usually)
    @TestVisible
    private static void resetRecursion() {
        executedHandlers.clear();
    }
}
