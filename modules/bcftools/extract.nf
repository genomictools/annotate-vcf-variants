process EXTRACT {
    tag "${cohort}"

    label 'simple'
    label 'bcftools'


    input:
    tuple val(cohort), val(file), path(index)

    output:
    tuple val(cohort), path("${cohort}.variants.tsv")

    script:
    def amb  = params.remove_ambiguous ? "bcftools view -e 'ALT=\"*\"' |" : "cat |"
    """
    # Extract variants
    bcftools view ${file} | \
    bcftools norm -m -any | \
    ${amb} \
    bcftools query -f '%CHROM\t%POS\t%REF\t%ALT\t%ID\t%TYPE\n' > ${cohort}.variants.tsv
    """
}
