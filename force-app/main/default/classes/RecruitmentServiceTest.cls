@IsTest
private class RecruitmentServiceTest {
    private static final String PRIMARY_EMPLOYER = 'Test Employer Primary';
    private static final String SECONDARY_EMPLOYER = 'Test Employer Secondary';

    @TestSetup
    static void createTestData() {
        Set<String> employerNames = new Set<String>{
            PRIMARY_EMPLOYER,
            SECONDARY_EMPLOYER
        };

        insert new List<Account>{
            new Account(Name = PRIMARY_EMPLOYER),
            new Account(Name = SECONDARY_EMPLOYER)
        };

        Map<String, Id> employerIds = new Map<String, Id>();
        for (Account employer : [
            SELECT Id, Name
            FROM Account
            WHERE Name IN :employerNames
        ]) {
            employerIds.put(employer.Name, employer.Id);
        }

        Consultant__c alex = makeConsultant(
            'Alex', 'Tester', 'alex.tester@example.com'
        );
        Consultant__c jordan = makeConsultant(
            'Jordan', 'Candidate', 'jordan.candidate@example.com'
        );
        insert new List<Consultant__c>{ alex, jordan };

        insert new List<Hiring__c>{
            makeHiring(employerIds.get(PRIMARY_EMPLOYER), alex.Id),
            makeHiring(employerIds.get(PRIMARY_EMPLOYER), alex.Id),
            makeHiring(employerIds.get(PRIMARY_EMPLOYER), jordan.Id),
            makeHiring(employerIds.get(SECONDARY_EMPLOYER), jordan.Id)
        };
    }

    private static Consultant__c makeConsultant(
        String firstName,
        String lastName,
        String email
    ) {
        return new Consultant__c(
            First_Name__c = firstName,
            Last_Name__c = lastName,
            Email__c = email
        );
    }

    private static Hiring__c makeHiring(Id employerId, Id consultantId) {
        return new Hiring__c(
            Employer__c = employerId,
            Consultant__c = consultantId,
            Hire_Date__c = Date.today()
        );
    }

    private static Account getEmployer(String accountName) {
        return [
            SELECT Id
            FROM Account
            WHERE Name = :accountName
            LIMIT 1
        ];
    }

    @IsTest
    static void returnsDistinctNamesAndHandlesOneHiring() {
        Account employer = getEmployer(PRIMARY_EMPLOYER);

        List<String> names =
            RecruitmentService.getConsultantNames(employer.Id);

        System.assertEquals(
            2, names.size(),
            'Expected two unique consultants despite three hiring records.'
        );
        System.assert(
            names.contains('Alex Tester'),
            'Expected Alex Tester in the results.'
        );
        System.assert(
            names.contains('Jordan Candidate'),
            'Expected Jordan Candidate in the results.'
        );

        Account soloEmployer = new Account(Name = 'Test Employer Single');
        insert soloEmployer;

        Consultant__c soloConsultant = makeConsultant(
            null, 'Consultant', 'solo.consultant@example.com'
        );
        insert soloConsultant;
        insert makeHiring(soloEmployer.Id, soloConsultant.Id);

        List<String> soloNames =
            RecruitmentService.getConsultantNames(soloEmployer.Id);

        System.assertEquals(
            1, soloNames.size(),
            'One hiring record should return one consultant name.'
        );
        System.assertEquals(
            'Consultant', soloNames[0],
            'A consultant without a first name should return only the last name.'
        );
    }

    @IsTest
    static void rejectsNullWrongTypeAndMissingEmployerIds() {
        Boolean nullRejected = false;
        try {
            RecruitmentService.getConsultantNames(null);
        } catch (RecruitmentService.RecruitmentException ex) {
            nullRejected = true;
        }
        System.assert(
            nullRejected,
            'A null employer Id should throw RecruitmentException.'
        );

        Consultant__c consultant = [
            SELECT Id
            FROM Consultant__c
            WHERE Email__c = 'alex.tester@example.com'
            LIMIT 1
        ];

        Boolean wrongTypeRejected = false;
        try {
            RecruitmentService.getConsultantNames(consultant.Id);
        } catch (RecruitmentService.RecruitmentException ex) {
            wrongTypeRejected = true;
        }
        System.assert(
            wrongTypeRejected,
            'A Consultant Id should be rejected as the wrong record type.'
        );

        Account deletedEmployer = new Account(Name = 'Test Employer Deleted');
        insert deletedEmployer;
        Id deletedEmployerId = deletedEmployer.Id;
        delete deletedEmployer;

        Boolean missingRejected = false;
        try {
            RecruitmentService.getConsultantNames(deletedEmployerId);
        } catch (RecruitmentService.RecruitmentException ex) {
            missingRejected = true;
        }
        System.assert(
            missingRejected,
            'A deleted or inaccessible employer Account should be rejected.'
        );
    }

    @IsTest
    static void mapsConsultantsAndHandlesFilterCases() {
        Account primaryEmployer = getEmployer(PRIMARY_EMPLOYER);
        Account secondaryEmployer = getEmployer(SECONDARY_EMPLOYER);

        Map<Id, Set<Id>> allEmployers =
            RecruitmentService.getConsultantsByEmployer();
        Map<Id, Set<Id>> nullFilter =
            RecruitmentService.getConsultantsByEmployer((Set<Id>) null);
        Map<Id, Set<Id>> selected =
            RecruitmentService.getConsultantsByEmployer(
                new Set<Id>{ primaryEmployer.Id }
            );
        Map<Id, Set<Id>> empty =
            RecruitmentService.getConsultantsByEmployer(new Set<Id>());
        Map<Id, Set<Id>> unmatched =
            RecruitmentService.getConsultantsByEmployer(
                new Set<Id>{ UserInfo.getUserId() }
            );

        System.assertEquals(
            2, allEmployers.get(primaryEmployer.Id).size(),
            'The primary employer should map to two unique consultants.'
        );
        System.assertEquals(
            1, allEmployers.get(secondaryEmployer.Id).size(),
            'The secondary employer should map to one consultant.'
        );
        System.assertEquals(
            allEmployers.size(), nullFilter.size(),
            'A null filter should behave like the no-argument method.'
        );
        System.assert(
            nullFilter.get(primaryEmployer.Id).containsAll(
                allEmployers.get(primaryEmployer.Id)
            ),
            'The null filter should preserve the primary employer consultant IDs.'
        );
        System.assertEquals(
            1, selected.size(),
            'Filtering for one employer should return one map entry.'
        );
        System.assertEquals(
            2, selected.get(primaryEmployer.Id).size(),
            'The selected employer should map to two unique consultant IDs.'
        );
        System.assertEquals(
            0, empty.size(),
            'An empty employer set should return an empty map.'
        );
        System.assertEquals(
            0, unmatched.size(),
            'An unrelated Id should match no employer hirings.'
        );
    }

    @IsTest
    static void handlesTwoHundredHiringRecords() {
        Account bulkEmployer = new Account(Name = 'Test Employer Bulk');
        insert bulkEmployer;

        List<Consultant__c> consultants = new List<Consultant__c>();
        for (Integer i = 0; i < 200; i++) {
            consultants.add(
                makeConsultant(
                    'Bulk' + i,
                    'Consultant',
                    'bulk.' + i + '@example.com'
                )
            );
        }
        insert consultants;

        List<Hiring__c> hirings = new List<Hiring__c>();
        for (Consultant__c consultant : consultants) {
            hirings.add(makeHiring(bulkEmployer.Id, consultant.Id));
        }
        insert hirings;

        Test.startTest();
        List<String> names =
            RecruitmentService.getConsultantNames(bulkEmployer.Id);
        Map<Id, Set<Id>> result =
            RecruitmentService.getConsultantsByEmployer(
                new Set<Id>{ bulkEmployer.Id }
            );
        Test.stopTest();

        System.assertEquals(
            200, names.size(),
            'The name method should return all 200 consultants.'
        );
        System.assertEquals(
            200, result.get(bulkEmployer.Id).size(),
            'The employer map should contain all 200 consultant IDs.'
        );
    }

    @IsTest
    static void countsWeekdaysAndDateEdgeCases() {
        Date monday = Date.newInstance(2024, 1, 8);
        Date nextMonday = Date.newInstance(2024, 1, 15);

        System.assertEquals(
            4, RecruitmentService.countWorkingDays(monday, nextMonday),
            'Only Tuesday through Friday count between these Mondays.'
        );
        System.assertEquals(
            4, RecruitmentService.countWorkingDays(nextMonday, monday),
            'Reversing the dates should give the same count.'
        );
        System.assertEquals(
            0, RecruitmentService.countWorkingDays(monday, monday),
            'Equal dates should return zero.'
        );
        System.assertEquals(
            0, RecruitmentService.countWorkingDays(monday, monday.addDays(1)),
            'Adjacent dates have no days between them.'
        );
        System.assertEquals(
            0, RecruitmentService.countWorkingDays(null, monday),
            'A null start date should return zero.'
        );
        System.assertEquals(
            0, RecruitmentService.countWorkingDays(monday, null),
            'A null end date should return zero.'
        );
        System.assertEquals(
            0,
            RecruitmentService.countWorkingDays(
                Date.newInstance(2024, 1, 6),
                Date.newInstance(2024, 1, 8)
            ),
            'Sunday is the only date between Saturday and Monday.'
        );
        System.assertEquals(
            1,
            RecruitmentService.countWorkingDays(
                Date.newInstance(2024, 1, 5),
                Date.newInstance(2024, 1, 9)
            ),
            'Only Monday counts between Friday and Tuesday.'
        );
        System.assertEquals(
            2607,
            RecruitmentService.countWorkingDays(
                Date.newInstance(2010, 1, 1),
                Date.newInstance(2020, 1, 1)
            ),
            'The ten-year interval should return 2607 weekdays, excluding endpoints.'
        );
    }

    @IsTest
    static void listsSortedObjectNamesAndHandlesRepeatedCalls() {
        RecruitmentService.OrgObjectNames first =
            RecruitmentService.listOrgObjects();
        RecruitmentService.OrgObjectNames second =
            RecruitmentService.listOrgObjects();

        System.assertEquals(
            first.standardObjects, second.standardObjects,
            'Repeated calls should return the same standard object names.'
        );
        System.assertEquals(
            first.customObjects, second.customObjects,
            'Repeated calls should return the same custom object names.'
        );
        System.assert(
            first.standardObjects.contains('Account'),
            'The standard object list should include Account.'
        );
        System.assert(
            first.customObjects.contains('Consultant__c'),
            'The custom object list should include Consultant__c.'
        );
        System.assert(
            first.customObjects.contains('Hiring__c'),
            'The custom object list should include Hiring__c.'
        );
        System.assert(
            first.customObjects.contains('Position__c'),
            'The custom object list should include Position__c.'
        );

        for (Integer i = 1; i < first.standardObjects.size(); i++) {
            System.assert(
                first.standardObjects[i - 1].compareTo(
                    first.standardObjects[i]
                ) <= 0,
                'Standard object names should be sorted alphabetically.'
            );
        }

        for (Integer i = 1; i < first.customObjects.size(); i++) {
            System.assert(
                first.customObjects[i - 1].compareTo(
                    first.customObjects[i]
                ) <= 0,
                'Custom object names should be sorted alphabetically.'
            );
        }
    }
}