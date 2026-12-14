/**
 * The Home part of the Insights service: the Console Home to-do list.
 *
 * Each line counts one kind of waiting work and names the screen whose wizard does it. Counts run
 * as the user: hours, applications, swaps, held messages, unfinished wizards, and background
 * checks come from the services that own them, so a line always matches the list it opens; the
 * rest are counted here in user mode. A kind the user may not see, or whose service is not built
 * yet, is left out, as is any kind with nothing waiting. Incidents are never shared (A23), so the
 * safety officer and admins count every open one and anyone else only those they reported.
 */
public with sharing class PW_InsightsHomeService implements PW_IInsightsHomeService {
    /** Shifts starting within this many days count as short when they still have open spots. */
    private static final Integer SHORT_SHIFT_DAYS = 3;
    /** Valid waiver signatures expiring within this many days count as expiring. */
    private static final Integer WAIVER_EXPIRY_DAYS = 30;
    private static final String LABEL_PREFIX = 'insights.todo.';

    /** Every kind, highest priority first, with the Console route of its screen. */
    private static final List<List<String>> KINDS = new List<List<String>>{
        new List<String>{ 'ApplicationsToReview', '#/applications' },
        new List<String>{ 'HoursToApprove', '#/hours/approve' },
        new List<String>{ 'SwapsToApprove', '#/swaps' },
        new List<String>{ 'ShiftsShort', '#/shifts' },
        new List<String>{ 'IncidentsOpen', '#/incidents' },
        new List<String>{ 'ChecksToReview', '#/background-checks' },
        new List<String>{ 'WaiversExpiring', '#/waivers/signed' },
        new List<String>{ 'HeldMessages', '#/messages' },
        new List<String>{ 'UnfinishedWizards', '#/setup' }
    };

    /**
     * What needs doing today, highest priority first. Kinds with nothing waiting are left out.
     * @return the to-do lines
     */
    public List<PW_HomeTodoDto> getHomeTodos() {
        Map<String, Source> sources = new Map<String, Source>{
            'ApplicationsToReview' => new ApplicationsSource(),
            'HoursToApprove' => new HoursSource(),
            'SwapsToApprove' => new SwapsSource(),
            'ShiftsShort' => new ShiftsSource(),
            'IncidentsOpen' => new IncidentsSource(),
            'ChecksToReview' => new ChecksSource(),
            'WaiversExpiring' => new WaiversSource(),
            'HeldMessages' => new MessagesSource(),
            'UnfinishedWizards' => new WizardsSource()
        };
        List<PW_HomeTodoDto> todos = new List<PW_HomeTodoDto>();
        for (Integer index = 0; index < KINDS.size(); index++) {
            Integer count = countOf(sources.get(KINDS[index][0]));
            if (count > 0) {
                todos.add(todo(index, count));
            }
        }
        return todos;
    }

    private static Integer countOf(Source source) {
        try {
            return source.count();
        } catch (PW_Exception error) {
            // Not allowed, or the owning service is not built yet: no line for this kind.
            return 0;
        } catch (QueryException error) {
            // User mode refused the count: the user may not see these records.
            return 0;
        } catch (SecurityException error) {
            // User mode refused the object: the user has no access to it.
            return 0;
        }
    }

    private static PW_HomeTodoDto todo(Integer index, Integer count) {
        String kind = KINDS[index][0];
        PW_HomeTodoDto line = new PW_HomeTodoDto();
        line.kind = kind;
        line.count = count;
        line.labelKey = LABEL_PREFIX + kind.left(1).toLowerCase() + kind.substring(1);
        line.route = KINDS[index][1];
        line.priority = index + 1;
        return line;
    }

    /** Counts one kind of waiting work. */
    private interface Source {
        /**
         * Counts the waiting records.
         * @return the count
         */
        Integer count();
    }

    /** Counts applications Submitted or In Review, from Intake.listReviewQueue. */
    private class ApplicationsSource implements Source {
        /**
         * Counts the waiting records.
         * @return the count
         */
        public Integer count() {
            PW_ReviewQueueFilterDto filter = new PW_ReviewQueueFilterDto();
            filter.statuses = new List<String>{ 'Submitted', 'In Review' };
            return PW_IntakeServices.applications().listReviewQueue(filter).size();
        }
    }

    /** Counts hours waiting for approval, from Hours.listHoursForApproval. */
    private class HoursSource implements Source {
        /**
         * Counts the waiting records.
         * @return the count
         */
        public Integer count() {
            return PW_HoursServices.approval().listHoursForApproval(new PW_HoursQueueFilterDto()).size();
        }
    }

    /** Counts claimed swaps waiting for approval, from Swaps.listSwapsForApproval. */
    private class SwapsSource implements Source {
        /**
         * Counts the waiting records.
         * @return the count
         */
        public Integer count() {
            return PW_SwapsServices.swaps().listSwapsForApproval().size();
        }
    }

    /** Counts background checks that need review, from ProviderSlots.listBackgroundChecks. */
    private class ChecksSource implements Source {
        /**
         * Counts the waiting records.
         * @return the count
         */
        public Integer count() {
            return PW_ProviderSlotsServices.checks().listBackgroundChecks(new List<String>{ 'Needs Review' }).size();
        }
    }

    /** Counts held bulk sends, from Messaging.listPendingSends. */
    private class MessagesSource implements Source {
        /**
         * Counts the waiting records.
         * @return the count
         */
        public Integer count() {
            return PW_MessagingServices.broadcasts().listPendingSends().size();
        }
    }

    /** Counts the user's unfinished wizards, from Setup.listWizardDrafts. */
    private class WizardsSource implements Source {
        /**
         * Counts the waiting records.
         * @return the count
         */
        public Integer count() {
            return PW_SetupServices.drafts().listWizardDrafts().size();
        }
    }

    /** Counts open shifts in the next few days that still need people. */
    private class ShiftsSource implements Source {
        /**
         * Counts the waiting records.
         * @return the count
         */
        public Integer count() {
            Datetime now = Datetime.now();
            return new PW_InsightsHomeSelector().countShiftsShort(now, now.addDays(SHORT_SHIFT_DAYS));
        }
    }

    /** Counts valid waiver signatures that expire soon. */
    private class WaiversSource implements Source {
        /**
         * Counts the waiting records.
         * @return the count
         */
        public Integer count() {
            Date today = Date.today();
            return new PW_InsightsHomeSelector().countWaiversExpiring(today, today.addDays(WAIVER_EXPIRY_DAYS));
        }
    }

    /** Counts incidents that are not closed. */
    private class IncidentsSource implements Source {
        /**
         * Counts the waiting records.
         * @return the count
         */
        public Integer count() {
            return new PW_InsightsHomeSelector().countIncidentsOpen();
        }
    }
}
