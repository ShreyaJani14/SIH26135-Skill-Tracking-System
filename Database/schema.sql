-- ============================================================
-- SKILLTRACK / SIH 26135
-- schema.sql
--
-- This script upgrades the EXISTING SkillTrack database.
--
-- It does NOT drop any database, schema, table, or data.
-- It is safe to run against the current 30-table database.
--
-- Final target: 33 tables
-- ============================================================

BEGIN;


-- ============================================================
-- 1. EXTENSION
-- ============================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;


-- ============================================================
-- 2. SCHEMAS
-- ============================================================

CREATE SCHEMA IF NOT EXISTS education;
CREATE SCHEMA IF NOT EXISTS training;
CREATE SCHEMA IF NOT EXISTS jobs;
CREATE SCHEMA IF NOT EXISTS employment;
CREATE SCHEMA IF NOT EXISTS followup;
CREATE SCHEMA IF NOT EXISTS analytics;
CREATE SCHEMA IF NOT EXISTS planning;


-- ============================================================
-- 3. TRAINEE PROFILE UPDATES
-- ============================================================

ALTER TABLE public.trainees
    ADD COLUMN IF NOT EXISTS legal_name VARCHAR(150);

ALTER TABLE public.trainees
    ADD COLUMN IF NOT EXISTS candidate_code VARCHAR(50);

ALTER TABLE public.trainees
    ADD COLUMN IF NOT EXISTS taluka VARCHAR(100);

ALTER TABLE public.trainees
    ADD COLUMN IF NOT EXISTS pincode VARCHAR(10);


CREATE UNIQUE INDEX IF NOT EXISTS uq_trainees_candidate_code
ON public.trainees(candidate_code)
WHERE candidate_code IS NOT NULL;


-- ============================================================
-- 4. EMPLOYER PROFILE UPDATES
-- ============================================================

ALTER TABLE public.employers
    ADD COLUMN IF NOT EXISTS registration_id VARCHAR(100);

ALTER TABLE public.employers
    ADD COLUMN IF NOT EXISTS cin VARCHAR(21);

ALTER TABLE public.employers
    ADD COLUMN IF NOT EXISTS gst_number VARCHAR(15);

ALTER TABLE public.employers
    ADD COLUMN IF NOT EXISTS company_type VARCHAR(50);

ALTER TABLE public.employers
    ADD COLUMN IF NOT EXISTS company_size VARCHAR(50);

ALTER TABLE public.employers
    ADD COLUMN IF NOT EXISTS city VARCHAR(100);

ALTER TABLE public.employers
    ADD COLUMN IF NOT EXISTS pincode VARCHAR(10);


CREATE UNIQUE INDEX IF NOT EXISTS uq_employers_registration_id
ON public.employers(registration_id)
WHERE registration_id IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS uq_employers_cin
ON public.employers(cin)
WHERE cin IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS uq_employers_gst_number
ON public.employers(gst_number)
WHERE gst_number IS NOT NULL;


-- ============================================================
-- 5. EMPLOYER VERIFICATION DOCUMENTS
--
-- Company-level verification documents.
--
-- Separate from employment.employment_evidence,
-- which belongs to a trainee's employment.
-- ============================================================

CREATE TABLE IF NOT EXISTS public.employer_verification_documents (

    document_id UUID PRIMARY KEY
        DEFAULT gen_random_uuid(),

    employer_id UUID NOT NULL,

    document_type VARCHAR(50) NOT NULL,

    document_name VARCHAR(255),

    document_url TEXT,

    uploaded_at TIMESTAMP NOT NULL
        DEFAULT CURRENT_TIMESTAMP,

    verification_status VARCHAR(20)
        DEFAULT 'pending',

    reviewer VARCHAR(100),

    review_date DATE,

    comments TEXT,

    CONSTRAINT fk_employer_verification_documents_employer
        FOREIGN KEY (employer_id)
        REFERENCES public.employers(employer_id)
        ON DELETE CASCADE
);


CREATE INDEX IF NOT EXISTS
idx_employer_verification_documents_employer
ON public.employer_verification_documents(employer_id);

CREATE INDEX IF NOT EXISTS
idx_employer_verification_documents_status
ON public.employer_verification_documents(verification_status);


-- ============================================================
-- 6. TRAINING BATCHES
-- ============================================================

CREATE TABLE IF NOT EXISTS training.batches (

    batch_id UUID PRIMARY KEY
        DEFAULT gen_random_uuid(),

    course_id UUID NOT NULL,

    batch_code VARCHAR(50) NOT NULL UNIQUE,

    scheme VARCHAR(100),

    start_date DATE,

    end_date DATE,

    total_contact_hours INTEGER,

    status VARCHAR(20)
        DEFAULT 'active',

    CONSTRAINT fk_batches_course
        FOREIGN KEY (course_id)
        REFERENCES training.courses(course_id)
        ON DELETE RESTRICT,

    CONSTRAINT chk_batches_dates
        CHECK (
            end_date IS NULL
            OR start_date IS NULL
            OR end_date >= start_date
        ),

    CONSTRAINT chk_batches_contact_hours
        CHECK (
            total_contact_hours IS NULL
            OR total_contact_hours >= 0
        )
);


CREATE INDEX IF NOT EXISTS
idx_batches_course
ON training.batches(course_id);

CREATE INDEX IF NOT EXISTS
idx_batches_status
ON training.batches(status);


-- ============================================================
-- 7. ENROLLMENT UPDATES
-- ============================================================

ALTER TABLE training.enrollments
    ADD COLUMN IF NOT EXISTS batch_id UUID;

ALTER TABLE training.enrollments
    ADD COLUMN IF NOT EXISTS completed_contact_hours INTEGER;

ALTER TABLE training.enrollments
    ADD COLUMN IF NOT EXISTS syllabus_percentage NUMERIC(5,2);

ALTER TABLE training.enrollments
    ADD COLUMN IF NOT EXISTS current_module VARCHAR(150);

ALTER TABLE training.enrollments
    ADD COLUMN IF NOT EXISTS current_topic VARCHAR(200);

ALTER TABLE training.enrollments
    ADD COLUMN IF NOT EXISTS target_assessment_date DATE;


-- Add batch FK only if it doesn't already exist

DO $$
BEGIN

    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conname = 'fk_enrollments_batch'
          AND conrelid = 'training.enrollments'::regclass
    ) THEN

        ALTER TABLE training.enrollments
        ADD CONSTRAINT fk_enrollments_batch
        FOREIGN KEY (batch_id)
        REFERENCES training.batches(batch_id)
        ON DELETE SET NULL;

    END IF;

END $$;


CREATE INDEX IF NOT EXISTS
idx_enrollments_batch
ON training.enrollments(batch_id);


-- ============================================================
-- 8. EMPLOYMENT EVIDENCE UPDATES
-- ============================================================

ALTER TABLE employment.employment_evidence
    ADD COLUMN IF NOT EXISTS document_name VARCHAR(255);

ALTER TABLE employment.employment_evidence
    ADD COLUMN IF NOT EXISTS file_size_bytes BIGINT;


CREATE INDEX IF NOT EXISTS
idx_employment_evidence_status
ON employment.employment_evidence(verification_status);


-- ============================================================
-- 9. FOLLOW-UP RESPONSE UPDATES
-- ============================================================

ALTER TABLE followup.followup_responses
    ADD COLUMN IF NOT EXISTS non_placement_reason_id UUID;

ALTER TABLE followup.followup_responses
    ADD COLUMN IF NOT EXISTS attrition_reason_id UUID;


-- Non-placement reason FK

DO $$
BEGIN

    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conname = 'fk_followup_responses_nonplacement_reason'
          AND conrelid = 'followup.followup_responses'::regclass
    ) THEN

        ALTER TABLE followup.followup_responses
        ADD CONSTRAINT fk_followup_responses_nonplacement_reason
        FOREIGN KEY (non_placement_reason_id)
        REFERENCES followup.non_placement_reasons(reason_id)
        ON DELETE SET NULL;

    END IF;

END $$;


-- Attrition reason FK

DO $$
BEGIN

    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conname = 'fk_followup_responses_attrition_reason'
          AND conrelid = 'followup.followup_responses'::regclass
    ) THEN

        ALTER TABLE followup.followup_responses
        ADD CONSTRAINT fk_followup_responses_attrition_reason
        FOREIGN KEY (attrition_reason_id)
        REFERENCES followup.attrition_reasons(reason_id)
        ON DELETE SET NULL;

    END IF;

END $$;


CREATE INDEX IF NOT EXISTS
idx_followup_responses_nonplacement
ON followup.followup_responses(non_placement_reason_id);

CREATE INDEX IF NOT EXISTS
idx_followup_responses_attrition
ON followup.followup_responses(attrition_reason_id);


-- ============================================================
-- 10. JOB APPLICATIONS
-- ============================================================

CREATE TABLE IF NOT EXISTS jobs.applications (

    application_id UUID PRIMARY KEY
        DEFAULT gen_random_uuid(),

    job_id UUID NOT NULL,

    trainee_id UUID NOT NULL,

    application_date DATE NOT NULL
        DEFAULT CURRENT_DATE,

    status VARCHAR(20) NOT NULL
        DEFAULT 'Applied',

    updated_at TIMESTAMP NOT NULL
        DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_applications_job
        FOREIGN KEY (job_id)
        REFERENCES jobs.jobs(job_id)
        ON DELETE CASCADE,

    CONSTRAINT fk_applications_trainee
        FOREIGN KEY (trainee_id)
        REFERENCES public.trainees(trainee_id)
        ON DELETE CASCADE,

    CONSTRAINT uq_job_trainee_application
        UNIQUE (job_id, trainee_id)
);


CREATE INDEX IF NOT EXISTS
idx_applications_job
ON jobs.applications(job_id);

CREATE INDEX IF NOT EXISTS
idx_applications_trainee
ON jobs.applications(trainee_id);

CREATE INDEX IF NOT EXISTS
idx_applications_status
ON jobs.applications(status);


-- ============================================================
-- 11. FINAL TABLE COUNT CHECK
-- ============================================================

DO $$
DECLARE
    table_count INTEGER;
BEGIN

    SELECT COUNT(*)
    INTO table_count
    FROM information_schema.tables
    WHERE table_type = 'BASE TABLE'
      AND table_schema IN (
          'public',
          'education',
          'training',
          'jobs',
          'employment',
          'followup',
          'analytics',
          'planning'
      );

    IF table_count <> 33 THEN

        RAISE WARNING
        'Expected 33 SkillTrack tables, found %',
        table_count;

    ELSE

        RAISE NOTICE
        'SUCCESS: SkillTrack now has exactly 33 tables.';

    END IF;

END $$;


COMMIT;


-- ============================================================
-- END OF schema.sql
-- ============================================================