# pipeline-p2go-homology

Weekly Jenkins pipeline that builds the MGI "p2go-homology" GAF: automated
mouse annotations inferred by orthology from human and rat, plus Protein2GO
annotations, produced by
[gopreprocess](https://github.com/geneontology/gopreprocess).

The product is published at
`https://mirror.geneontology.io/mgi-p2go-homology.gaf.gz`, with a dated copy
of every published run under
`https://mirror.geneontology.io/p2go-homology-archive/`.

**EBI GOA ingests the published file.** Do not rename or move it, or stop
publishing it, without coordinating with GOA.

## What a run does

| Stage | What happens |
|---|---|
| Generate | Runs gopreprocess (`TARGET_GO_PREPROCESS_BRANCH`) in a container: downloads its inputs, converts the rat and human orthology annotations and the Protein2GO annotations, and merges them. |
| Check | Compares the result with the published file and fails the run if it has lost more than `SANITY_MAX_DROP` of the annotations, in total or under either orthology reference (`scripts/check-output.py`). |
| Publish | Only on `main` and only when the `PUBLISH` parameter is true: uploads the dated copy, then overwrites the stable key and invalidates the CDN. |

Whatever a run produced, pass or fail, is copied to
`https://skyhook.geneontology.io/pipeline-p2go-homology/<branch>/`: the
product, the per-stage GAFs, the human and rat inputs that were read, the
stage logs, and the comparison report. Nothing is read back from there.

## Running it

The pipeline runs on Thursdays at 08:00 Pacific. Scheduled runs use the
default value of `PUBLISH`, set in the `Jenkinsfile`. A manual run with
`PUBLISH` unticked builds and checks the file without publishing it.

To test a gopreprocess change before it is merged, point
`TARGET_GO_PREPROCESS_BRANCH` at its branch on a branch of this repository;
only `main` can publish.

## Rolling back a published file

Copy a dated file back over the stable key and invalidate the CDN. The
commands, and the reasons the bucket is not versioned, are in the
operations repository's `docs/p2go-homology-mirror.md`.
