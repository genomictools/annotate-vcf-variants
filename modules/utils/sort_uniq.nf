process SORT_UNIQ {

    input:
    path variants_file

    output:
    path "${variants_file.simpleName}.unique.txt"

    script:
    """
    cat ${variants_file} | sort -Vu > ${variants_file.simpleName}.unique.txt
    """
}
