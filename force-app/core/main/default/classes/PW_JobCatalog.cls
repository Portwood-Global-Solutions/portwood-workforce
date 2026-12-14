/**
 * The catalog of Portwood scheduled jobs. A job joins the catalog by being a `PW_*Job` class that
 * implements `PW_ScheduledJob` (or, until CON-005, `Schedulable` and `PW_JobCatalog.ScheduledJob`)
 * with a public no-argument constructor; no shared list has to be edited. Every job is scheduled
 * as `new PW_ScheduledWork(className)`, so a scheduled job holds no other Portwood code and never
 * blocks a deploy or an upgrade (A50, docs/build/job-catalog.md). The setup assistant lists `entries()` and calls
 * `schedule(className)` for each job that is not scheduled (one job per call, because
 * `System.schedule` counts against limits), and `unscheduleAll()` before an uninstall.
 */
public inherited sharing class PW_JobCatalog {
    /** Prefix of every Portwood scheduled job name, so Portwood jobs are easy to find in Setup. */
    public static final String NAME_PREFIX = 'Portwood: ';
    /**
     * The prefix this transaction schedules, lists, and stops under. Tests set their own (PLT-020),
     * so they never see, collide with, or stop the org's real Portwood jobs.
     */
    @TestVisible
    private static String namePrefix = NAME_PREFIX;
    private static final String CLASS_PATTERN = 'PW\\_%Job';

    /**
     * The old job interface, for jobs not yet converted to PW_ScheduledJob. CON-005 removes it.
     */
    public interface ScheduledJob {
        /**
         * When the job runs, as a Salesforce cron expression, for example `0 15 3 * * ?`.
         * @return the cron expression
         */
        String cronExpression();
    }

    /**
     * Lists every catalog job and whether it is scheduled.
     * @return the entries, sorted by class name
     */
    public static List<Entry> entries() {
        Map<String, CronTrigger> triggersByName = scheduledByName();
        List<Entry> result = new List<Entry>();
        for (ApexClass jobClass : [
            SELECT Name
            FROM ApexClass
            WHERE NamespacePrefix = NULL AND Name LIKE :CLASS_PATTERN
            WITH USER_MODE
            ORDER BY Name
            LIMIT 500
        ]) {
            String cron = cronOf(instantiate(jobClass.Name));
            if (cron != null) {
                Entry entry = new Entry(jobClass.Name, cron);
                entry.attach(triggersByName.get(entry.jobName));
                result.add(entry);
            }
        }
        return result;
    }

    /**
     * Schedules one catalog job, unless it is already scheduled.
     * @param className the job's Apex class name
     * @return the job's catalog entry after scheduling
     * @throws PW_Exception when the class is not a catalog job
     */
    public static Entry schedule(String className) {
        Entry match;
        for (Entry entry : entries()) {
            if (entry.className.equalsIgnoreCase(className)) {
                match = entry;
            }
        }
        if (match == null) {
            throw new PW_Exception(className + ' is not a Portwood catalog job');
        }
        if (match.cronTriggerId == null) {
            match.cronTriggerId = System.schedule(
                match.jobName,
                match.cronExpression,
                new PW_ScheduledWork(match.className)
            );
            match.state = 'WAITING';
        }
        return match;
    }

    /**
     * Stops every scheduled Portwood job.
     * @return the number of jobs stopped
     */
    public static Integer unscheduleAll() {
        Map<String, CronTrigger> triggersByName = scheduledByName();
        for (CronTrigger scheduled : triggersByName.values()) {
            System.abortJob(scheduled.Id);
        }
        return triggersByName.size();
    }

    private static Map<String, CronTrigger> scheduledByName() {
        String namePattern = namePrefix + '%';
        Map<String, CronTrigger> byName = new Map<String, CronTrigger>();
        for (CronTrigger scheduled : [
            SELECT Id, CronJobDetail.Name, NextFireTime, State
            FROM CronTrigger
            WHERE CronJobDetail.Name LIKE :namePattern
            WITH USER_MODE
            LIMIT 500
        ]) {
            byName.put(scheduled.CronJobDetail.Name, scheduled);
        }
        return byName;
    }

    /**
     * Reads a catalog job's schedule.
     * @param instance an instance of a PW_*Job class, or null
     * @return the job's cron expression, or null when the instance is not a catalog job
     */
    private static String cronOf(Object instance) {
        if (instance instanceof PW_ScheduledJob) {
            return ((PW_ScheduledJob) instance).cronExpression();
        }
        if (instance instanceof ScheduledJob && instance instanceof Schedulable) {
            return ((ScheduledJob) instance).cronExpression();
        }
        return null;
    }

    private static Object instantiate(String className) {
        Type jobType = Type.forName(className);
        if (jobType == null) {
            return null;
        }
        try {
            return jobType.newInstance();
        } catch (Exception error) {
            // A PW_*Job without a public no-argument constructor is not a catalog job.
            return null;
        }
    }

    /**
     * One catalog job.
     */
    public inherited sharing class Entry {
        /** The job's Apex class. */
        public String className { get; private set; }
        /** The scheduled job name: the prefix plus the class name. */
        public String jobName { get; private set; }
        /** When the job runs. */
        public String cronExpression { get; private set; }
        /** The scheduled job, or null when not scheduled. */
        public Id cronTriggerId { get; private set; }
        /** The scheduled job's state, or null when not scheduled. */
        public String state { get; private set; }
        /** The next run, or null when not scheduled. */
        public Datetime nextFireTime { get; private set; }

        private Entry(String className, String cronExpression) {
            this.className = className;
            this.jobName = namePrefix + className;
            this.cronExpression = cronExpression;
        }

        private void attach(CronTrigger scheduled) {
            if (scheduled != null) {
                this.cronTriggerId = scheduled.Id;
                this.state = scheduled.State;
                this.nextFireTime = scheduled.NextFireTime;
            }
        }
    }
}
