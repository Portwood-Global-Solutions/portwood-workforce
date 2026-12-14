/**
 * Tests for PW_SharedLimit: a limit the whole org shares, spread over several rows and counted as
 * a request's last step (red team RT-15).
 */
@IsTest(testFor='ApexClass:PW_SharedLimit, ApexClass:PW_ThresholdMarker')
private class PW_SharedLimitTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static PW_SharedLimit limitOf(String key, Integer max, Integer windowSeconds) {
        return new PW_SharedLimit(new PW_RateLimiter.Rule(key, max, windowSeconds).onlyAllowed());
    }

    private static void seed(String key, Map<Integer, Integer> countByRow, Datetime started) {
        List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
        for (Integer row : countByRow.keySet()) {
            rows.add(
                new Map<Schema.SObjectField, Object>{
                    PW_Rate_Limit_Bucket__c.PW_Bucket_Digest__c => PW_SharedLimit.digests(key)[row],
                    PW_Rate_Limit_Bucket__c.PW_Window_Start__c => started,
                    PW_Rate_Limit_Bucket__c.PW_Count__c => countByRow.get(row)
                }
            );
        }
        PW_TestDataFactory.createRateLimitBuckets(rows);
    }

    private static Decimal total(String key) {
        List<String> digests = PW_SharedLimit.digests(key);
        Decimal found = 0;
        for (PW_Rate_Limit_Bucket__c bucket : [
            SELECT PW_Count__c
            FROM PW_Rate_Limit_Bucket__c
            WHERE PW_Bucket_Digest__c IN :digests
            WITH SYSTEM_MODE
        ]) {
            found += bucket.PW_Count__c;
        }
        return found;
    }

    @IsTest
    static void spreadsALimitOverOneRowPerTenUpToSixteen() {
        List<Integer> rows = new List<Integer>();
        System.runAs(runner()) {
            for (Integer max : new List<Integer>{ 1, 19, 50, 1000, 100000 }) {
                rows.add(PW_SharedLimit.rowsFor(max));
            }
        }
        Assert.areEqual(new List<Integer>{ 1, 1, 5, 16, 16 }, rows, 'A race can pass a limit by less than a tenth');
        Assert.areEqual(PW_Digest.sha256Hex('k'), PW_SharedLimit.digests('k')[0], 'Row 0 is the plain key\'s row');
        Assert.areEqual(
            PW_SharedLimit.MAX_ROWS,
            new Set<String>(PW_SharedLimit.digests('k')).size(),
            'Each row its own'
        );
    }

    @IsTest
    static void checksTheLimitAgainstTheSumOfEveryRow() {
        System.runAs(runner()) {
            seed('spread', new Map<Integer, Integer>{ 0 => 9, 1 => 10, 2 => 10, 3 => 10 }, Datetime.now());
            PW_SharedLimit last = limitOf('spread', 40, 900);
            Assert.isTrue(last.isOpen(), 'One more fits');
            Assert.isTrue(last.count(), 'The 40th request is allowed');
            Assert.areEqual(40, last.rule.count, 'It saw the total of all four rows');
            PW_SharedLimit over = limitOf('spread', 40, 900);
            Assert.isFalse(over.isOpen(), 'Nothing more fits');
            Assert.isFalse(over.count(), 'The 41st is refused');
            Assert.isFalse(over.rule.counted, 'And not counted');
        }
        Assert.areEqual(40, total('spread'), 'Only allowed requests are counted');
    }

    @IsTest
    static void aRefusedCountUndoesWhatTheRequestDidSinceItStarted() {
        System.runAs(runner()) {
            seed('full', new Map<Integer, Integer>{ 0 => 10 }, Datetime.now());
            PW_SharedLimit full = limitOf('full', 10, 900);
            PW_TestDataFactory.createContacts(1);
            Assert.isFalse(full.count(), 'Refused');
        }
        Assert.areEqual(0, [SELECT COUNT() FROM Contact WITH SYSTEM_MODE], 'What it saved after the start is undone');
        Assert.areEqual(10, total('full'), 'And nothing was counted');
    }

    @IsTest
    static void locksOneRowAndReadsTheOthersOnceThenUsesWhatItHolds() {
        List<String> work = new List<String>();
        System.runAs(runner()) {
            for (Integer i = 0; i < 3; i++) {
                PW_SharedLimit busy = limitOf('busy', 1000, 86400);
                Integer queries = Limits.getQueries();
                Integer statements = Limits.getDmlStatements();
                Assert.isTrue(busy.count(), 'Allowed');
                work.add(
                    (Limits.getQueries() - queries) +
                        ' queries, ' +
                        (Limits.getDmlStatements() - statements) +
                        ' writes'
                );
            }
        }
        Assert.areEqual(
            new List<String>{ '2 queries, 1 writes', '0 queries, 1 writes', '0 queries, 1 writes' },
            work,
            'The first count locks its row and reads the rest; later ones in the transaction use what it holds'
        );
        Assert.areEqual(3, total('busy'), 'Every count is saved');
        Assert.areEqual(1, [SELECT COUNT() FROM PW_Rate_Limit_Bucket__c WITH SYSTEM_MODE], 'All on the row it holds');
    }

    @IsTest
    static void isOpenReadsWithoutALockOrACount() {
        List<Integer> queries = new List<Integer>();
        System.runAs(runner()) {
            PW_SharedLimit peek = limitOf('peek', 1000, 86400);
            Integer before = Limits.getQueries();
            Assert.isTrue(peek.isOpen(), 'Open');
            queries.add(Limits.getQueries() - before);
            peek.count();
            before = Limits.getQueries();
            Assert.isTrue(limitOf('peek', 1000, 86400).isOpen(), 'Still open');
            queries.add(Limits.getQueries() - before);
        }
        Assert.areEqual(new List<Integer>{ 1, 0 }, queries, 'One read, then none once the transaction holds a row');
        Assert.areEqual(1, total('peek'), 'Looking counts nothing');
    }

    @IsTest
    static void aRowAParallelRequestMadeFirstIsCountedAgain() {
        String digest = PW_SharedLimit.digests('raced')[0];
        System.runAs(runner()) {
            seed('raced', new Map<Integer, Integer>{ 0 => 3 }, Datetime.now());
            PW_SharedLimit raced = limitOf('raced', 5, 900);
            // As if it locked before the other request saved the row: it finds none and makes one.
            Assert.isNull(
                raced.countLocked(digest, new List<PW_Rate_Limit_Bucket__c>()),
                'The duplicate is reported, not thrown'
            );
            Assert.isTrue(
                raced.countLocked(digest, PW_RateLimitSystem.lockBuckets(new Set<String>{ digest })),
                'Counted again on the row the other request saved'
            );
            Assert.areEqual(4, raced.rule.count, 'On top of its count');
        }
        Assert.areEqual(1, [SELECT COUNT() FROM PW_Rate_Limit_Bucket__c WITH SYSTEM_MODE], 'No second row');
        Assert.areEqual(4, total('raced'), 'Counted once');
    }

    @IsTest
    static void rowsWhoseWindowEndedCountNothingAndNewWindowsEndWithTheOthers() {
        Datetime live = Datetime.newInstance(Datetime.now().addMinutes(-10).getTime() / 1000 * 1000);
        System.runAs(runner()) {
            seed('windows', new Map<Integer, Integer>{ 1 => 5 }, Datetime.now().addHours(-2));
            seed('windows', new Map<Integer, Integer>{ 2 => 3 }, live);
            PW_SharedLimit windows = limitOf('windows', 40, 3600);
            Assert.isTrue(windows.count(), 'Allowed');
            Assert.areEqual(4, windows.rule.count, 'The row whose window ended counts nothing');
        }
        Datetime hourAgo = Datetime.now().addHours(-1);
        for (PW_Rate_Limit_Bucket__c row : [
            SELECT PW_Window_Start__c
            FROM PW_Rate_Limit_Bucket__c
            WHERE PW_Window_Start__c > :hourAgo
            WITH SYSTEM_MODE
        ]) {
            Assert.areEqual(live, row.PW_Window_Start__c, 'Every row counting now ends with the others');
        }
    }

    private static PW_SharedLimit uncounted(String key, Integer max, Integer windowSeconds) {
        return new PW_SharedLimit(new PW_RateLimiter.Rule(key, max, windowSeconds).onlyAllowed().countNothing());
    }

    @IsTest
    static void nearAThresholdOnlyTheFirstCountedRequestLocksAndTakesTheMarker() {
        List<String> seen = new List<String>();
        System.runAs(runner()) {
            // A limit of 40 on 4 rows: the band is a total before the request of 36 to 39.
            seed('watched', new Map<Integer, Integer>{ 0 => 35 }, Datetime.now());
            List<PW_SharedLimit> requests = new List<PW_SharedLimit>{
                limitOf('watched', 40, 900).watch(40),
                uncounted('watched', 40, 900).watch(40),
                limitOf('watched', 40, 900).watch(40),
                limitOf('watched', 40, 900).watch(40),
                uncounted('watched', 40, 900).watch(40),
                // One that did not watch the threshold sees the marker as this transaction holds it.
                limitOf('watched', 40, 900)
            };
            for (PW_SharedLimit request : requests) {
                Integer queries = Limits.getQueries();
                request.count();
                if (seen.isEmpty()) {
                    seen.add('count ' + (Limits.getQueries() - queries));
                }
                queries = Limits.getQueries();
                Integer statements = Limits.getDmlStatements();
                Boolean first = request.firstToReach(40);
                seen.add(
                    first + ' ' + (Limits.getQueries() - queries) + ' ' + (Limits.getDmlStatements() - statements)
                );
            }
            seen.add(String.valueOf(limitOf('far', 1000, 900).firstToReach(1000)));
        }
        Assert.areEqual(
            new List<String>{
                'count 2',
                'false 0 0',
                'false 0 0',
                'true 1 1',
                'false 0 0',
                'false 0 0',
                'false 0 0',
                'false'
            },
            seen,
            'The count reads a watched marker with its rows, in its usual two queries; in the band only the first counted request locks and takes the marker, and the rest, counted or not, do no more (red team RT-13, RT-16)'
        );
    }

    @IsTest
    static void aMarkerTakenInAnEarlierWindowIsTakenAgain() {
        List<Boolean> seen = new List<Boolean>();
        System.runAs(runner()) {
            seed('rewatched', new Map<Integer, Integer>{ 0 => 36 }, Datetime.now());
            // The marker as an earlier window left it.
            PW_TestDataFactory.createRateLimitBuckets(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        PW_Rate_Limit_Bucket__c.PW_Bucket_Digest__c => PW_Digest.sha256Hex('reached:40:rewatched'),
                        PW_Rate_Limit_Bucket__c.PW_Window_Start__c => Datetime.now().addSeconds(-1000),
                        PW_Rate_Limit_Bucket__c.PW_Count__c => 1
                    }
                }
            );
            for (Integer i = 0; i < 2; i++) {
                PW_SharedLimit request = limitOf('rewatched', 40, 900).watch(40);
                request.count();
                seen.add(request.firstToReach(40));
            }
            // As if this request read the marker free just before a parallel one took it.
            seen.add(
                PW_ThresholdMarker.take(PW_Digest.sha256Hex('reached:40:rewatched'), Datetime.now().addMinutes(-1))
            );
            // A request that did not watch the threshold reads the marker when asked.
            seed('unwatched', new Map<Integer, Integer>{ 0 => 36 }, Datetime.now());
            PW_SharedLimit unwatched = limitOf('unwatched', 40, 900);
            unwatched.count();
            seen.add(unwatched.firstToReach(40));
        }
        Assert.areEqual(
            new List<Boolean>{ true, false, false, true },
            seen,
            'A new window takes the marker again, once; a request that finds it taken once it holds the lock leaves it; an unwatched threshold is read when asked'
        );
    }

    @IsTest
    static void takeBackUndoesTheCountAndTheNextCountReadsTheRowsAgain() {
        List<String> seen = new List<String>();
        System.runAs(runner()) {
            seed('returned', new Map<Integer, Integer>{ 0 => 5 }, Datetime.now());
            seed('full', new Map<Integer, Integer>{ 0 => 1 }, Datetime.now());
            PW_SharedLimit taken = limitOf('returned', 40, 900);
            taken.count();
            seen.add(String.valueOf(total('returned')));
            taken.takeBack();
            seen.add(total('returned') + ' ' + taken.firstToReach(6));
            PW_SharedLimit next = limitOf('returned', 40, 900);
            next.count();
            seen.add(next.rule.count + ' ' + total('returned'));
            PW_SharedLimit refused = limitOf('full', 1, 900);
            refused.count();
            Integer statements = Limits.getDmlStatements();
            refused.takeBack();
            seen.add(String.valueOf(Limits.getDmlStatements() - statements));
        }
        Assert.areEqual(
            new List<String>{ '6', '5 false', '6 6', '0' },
            seen,
            'Taking a count back undoes it; the next count reads the rows again; a refused count has nothing to take back'
        );
    }

    @IsTest
    static void refusesAMissingRule() {
        Boolean refused = false;
        System.runAs(runner()) {
            try {
                new PW_SharedLimit(null);
            } catch (PW_Exception error) {
                refused = true;
            }
        }
        Assert.isTrue(refused, 'A shared limit needs a rule');
    }
}
