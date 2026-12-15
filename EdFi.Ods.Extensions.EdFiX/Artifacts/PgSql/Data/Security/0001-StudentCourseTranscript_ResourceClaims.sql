-- SPDX-License-Identifier: Apache-2.0
-- Licensed to the Ed-Fi Alliance under one or more agreements.
-- The Ed-Fi Alliance licenses this file to you under the Apache License, Version 2.0.
-- See the LICENSE and NOTICES files in the project root for more information.

INSERT INTO dbo.ResourceClaims
            (ResourceName,
             ClaimName,
             ParentResourceClaimId)
SELECT 'courseSequenceDescriptor',
       'http://ed-fi.org/ods/identity/claims/ed-fi-x/courseSequenceDescriptor',
       (SELECT ResourceClaimId
        FROM   dbo.ResourceClaims
        WHERE  ResourceName = 'systemDescriptors')
WHERE NOT EXISTS (SELECT 1
                  FROM   dbo.ResourceClaims
                  WHERE  ClaimName = 'http://ed-fi.org/ods/identity/claims/ed-fi-x/courseSequenceDescriptor');

INSERT INTO dbo.ResourceClaims
            (ResourceName,
             ClaimName,
             ParentResourceClaimId)
SELECT 'studentCourseTranscript',
       'http://ed-fi.org/ods/identity/claims/ed-fi-x/studentCourseTranscript',
       (SELECT ResourceClaimId
        FROM   dbo.ResourceClaims
        WHERE  ResourceName = 'relationshipBasedData')
WHERE NOT EXISTS (SELECT 1
                  FROM   dbo.ResourceClaims
                  WHERE  ClaimName = 'http://ed-fi.org/ods/identity/claims/ed-fi-x/studentCourseTranscript');
