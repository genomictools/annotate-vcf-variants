### Introduction

This workflow annotates variants using different databases, tools or APIs. 
The output of the workflow is a copy of the input VCF with added annotation
fields.

The workflow is designed to
- Have a unified interface so it can be extende with other tools (VCF in, VCF out)
- Extract unique variants from all input VCF so each variant will be annotated only once
- Split the variants into chunks so that the tools can be run in parallel
  
### Usage

`--cohorts` and `--output_dir` are required inputs. The input to `--cohorts`
is a CSV file with three columns: `cohort,file,index`

The typical command looks like the following. 

```bash
nextflow run genomictools/annotate-vcf-variants/main.nf \
    --output_dir results/ \
    --cohorts cohorts_input.csv
```

### Inputs & Parameters

The workflow supports multiple annotation tools via the `tools` parameter, which accepts a comma-separated list:
  - `vep`
  - `spliceai`
  - `pangolin`
  - `alphagenome`
  - `atsnp`
  - `deepmvp`

#### Common Parameters
- `chunk`: Default 300 - Number of variants per chunk for parallel processing
- `top_n`: Default 1 - Number of rows kept per allele for tools that return many rows (atSNP: largest |log_lik_ratio|, AlphaGenome: largest |quantile_score|); 0 keeps all rows
- `remove_ambiguous`: Default true - Remove ambiguous variants
- `version`: Tool-specific version string

#### VEP (Ensembl Variant Effect Predictor)
- `species`: Default 'human' - Organism species
- `assembly`: Default 'GRCh38' - Genome assembly
- `vep_cache`: Path to VEP cache directory (required)
- `fasta`: Path to reference FASTA file (required)
- `cadd_snv`: Path to CADD SNV database (optional)
- `cadd_indel`: Path to CADD indel database (optional)
- `spliceai_snv`: Path to SpliceAI SNV database (optional)
- `spliceai_indel`: Path to SpliceAI indel database (optional)
- `gnomad`: Path to gnomAD database VCF (optional)
- `clinvar`: Path to ClinVar database (optional)
- `human_ancestor`: Path to human ancestor FASTA (optional)
- `loftee_conserv`: LoFtEE conservation file (required with `human_ancestor`)
- `loftee_gerp`: LoFtEE GERP file (required with `human_ancestor`)
- `filter_position`: Default 0.05 - LoFtEE filter position
- `min_intron_size`: Default 15 - LoFtEE minimum intron size

#### SpliceAI
- `assembly`: Default 'GRCh38' - Genome assembly
- `masked`: Default true - Use masked sequence input
- `fasta`: Path to reference FASTA file (optional)

#### Pangolin
- `assembly`: Default 'GRCh38' - Genome assembly
- `masked`: Default true - Use masked sequence
- `distance`: Default 50 - Distance for annotation
- `fasta`: Path to reference FASTA file (required)
- `annotation`: Path to annotation file (required)

#### atSNP
- `species`: Default 'human' - Organism species
- `motifs`: Default "ENCODE" - Motif database to use

#### AlphaGenome
- `species`: Default 'human' - Organism species (homo_sapiens or human)
- `seq_length`: Default "1MB" - Sequence context length
- `API_KEY`: AlphaGenome API key (required, set via `nextflow secret set API_KEY <key>`)

#### DeepMVP
- `assembly`: Default 'GRCh38' - Genome assembly
- `missense_only`: Default false - Only annotate missense variants
- `models`: Path to DeepMVP model directory (required)
- `uniprot`: Path to UniProt database (required)
  
### Output

The pipeline consists of three subworkflows that are executed in order

1. `split_vcf`: extracts variants from the VCF, splits multiallelic sites into one row per ALT allele,
   splits the rows into chunks and converts them back to VCF
2. `run_tool`: runs the annotation tools on the normalized chunks. Every tool output is converted
   to the same per-allele table (`CHROM POS REF ALT VALUE`, first line = `##INFO` header) and
   the chunks of each tool are concatenated
3. `annotate_vcf`: merges the per-allele values of each tool back to the original multiallelic
   sites (one value per ALT, `Number=A`; several values of the same allele are joined with `~`)
   and copies them to the original VCF file. The INFO tag is named after the tool

The final output is a found in `annotated/<cohort>.<species/assembly>.<version>.vcf.gz`
and is a copy of the input VCF with annotations.

## Example

A VCF test dataset can be downloaded from [here](https://raw.githubusercontent.com/genomictools/test-datasets/refs/heads/annotate-vcf-variants/pheno.variants.vcf.gz)
 and an index from [here](https://raw.githubusercontent.com/genomictools/test-datasets/refs/heads/annotate-vcf-variants/pheno.variants.vcf.gz.tbi)

1. Create `cohort_info.csv`
```bash
# Create input file
echo "cohort,file,index" > cohort_info.csv
echo "cohort1,pheno.variants.vcf.gz,pheno.variants.vcf.gz.tbi" >> cohort_info.csv
```

2. Create `params.json`
```json
{
  "cohort_info" : "cohort_info.csv",
  "tools"       : "alphagenome",
  "version"     : "0.1",
  "species"     : "human",
  "seq_length"  : "1MB"
}
```

3. Run workflow
```bash
# Run workflow
nextflow run annotate-vcf-variants/main.nf \
    --output_dir results/ \
    -profile local \
    -params-file params.json
```

4. Explore output
```bash
# output
$ ls -R results/
# results/annotations/alphagenome:
# human.alphagenome.0.1.chunk.1.scores.tsv       (raw tool output, symlinks to work/)
# human.alphagenome.0.1.chunk.2.scores.tsv
# human.alphagenome.0.1.chunk.3.scores.tsv
# human.alphagenome.0.1.annotations.tsv.gz       (per-allele table: CHROM POS REF ALT VALUE)
# human.alphagenome.0.1.annotations.tsv.gz.tbi

# results/annotated:
# cohort1.human.0.1.vcf.gz
# cohort1.human.0.1.vcf.gz.tbi
# cohort1.human.0.1.log
```

```bash
# headers
$ diff <(bcftools view -h pheno.variants.vcf.gz) <(bcftools view -h results/annotated/cohort1.human.0.1.vcf.gz)
# > ##INFO=<ID=alphagenome,Number=A,Type=String,Description=AlphaGenome predictions. Format: variant_id|scored_interval|gene_id|gene_name|gene_type|gene_strand|junction_Start|junction_End|output_type|variant_scorer|track_name|track_strand|Assay title|ontology_curie|biosample_name|biosample_type|transcription_factor|histone_mark|gtex_tissue|raw_score|quantile_score>
```

```bash
# AlphaGenome tag
$ bcftools query -f '%alphagenome\n' results/annotated/cohort1.human.0.1.vcf.gz | head -1 | cut -d ',' -f 1,2 | tr ',' '\n'
# chr1:11030859:C>A|chr1:10506571-11555147:.|.|.|.|.|.|.|ATAC|CenterMaskScorer(requested_output=ATAC/width=501/aggregation_type=DIFF_LOG2_SUM)|CL:0000084_ATAC-seq|.|ATAC-seq|CL:0000084|T-cell|primary_cell|.|.|.|-0.045094967|-0.8940993
# chr1:11030859:C>A|chr1:10506571-11555147:.|.|.|.|.|.|.|ATAC|CenterMaskScorer(requested_output=ATAC/width=501/aggregation_type=DIFF_LOG2_SUM)|CL:0000100_ATAC-seq|.|ATAC-seq|CL:0000100|motor_neuron|in_vitro_differentiated_cells|.|.|.|0.0033369064|0.0691056
```

