#!/bin/bash

STORAGE_PATH="./storage"
CURR_DB=""

function main_menu {

    while true; do
        select choice in "Create DB" "List DBs" "Connect to DB" "Drop DB" "Exit"
        do
            case $choice in
                "Create DB")
                    read -p "Enter DB name: " db_name
                    mkdir -p $STORAGE_PATH/$db_name
                    ;; 
                "List DBs")
                    ls -1 $STORAGE_PATH
                    ;;
                "Connect to DB")
                    read -p "Enter DB name: " db_name
                    if [ -d "$STORAGE_PATH/$db_name" ]; then
                        # cd $STORAGE_PATH/$db_name
                        CURR_DB=$db_name
                        return 0
                    else
                        echo "Database not found"
                    fi
                    ;;
                "Drop DB")
                    read -p "Enter DB name: " db_name
                    if [ -d "$STORAGE_PATH/$db_name" ]; then
                        rm -r "${STORAGE_PATH:?}/${db_name:?}"
                        echo "Database $db_name dropped"
                    else
                        echo "Database not found"
                    fi
                    ;;
                "Exit")
                    return 1
                    ;;
                *)
                    echo Invalid choice
                    ;;
            esac
            break
        done
    done

}

function insert_record {
    typeset table_name
    table_name=$1
    typeset -a fields
    typeset -a values
    typeset -a col_types
    typeset pk_col

    # Read metadata
    fields_line=$(sed -n '1p' "$STORAGE_PATH/$CURR_DB/$table_name")
    types_line=$(sed -n '2p' "$STORAGE_PATH/$CURR_DB/$table_name")
    pk_col=$(sed -n '3p' "$STORAGE_PATH/$CURR_DB/$table_name")

    IFS='|' read -r -a fields <<< "$fields_line"
    IFS='|' read -r -a col_types <<< "$types_line"

    oldIFS=$IFS
    IFS='|'
    
    for i in "${!fields[@]}"
    do
        col_name="${fields[$i]}"
        col_type="${col_types[$i]}"

        while true; do
            read -p "Enter $col_name ($col_type): " value
            
            if [ "$value" == "" ]; then
                echo "Value cannot be empty"
                continue
            fi
            if [[ "$value" == *"|"* ]]; then
                 echo "Value cannot contain '|'"
                 continue
            fi

            # Type Validation
            if [[ "$col_type" == "int" ]]; then
                if [[ ! "$value" =~ ^[0-9]+$ ]]; then
                    echo "Invalid input. Expected integer."
                    continue
                fi
            fi

            # PK Validation
            if [[ "$col_name" == "$pk_col" ]]; then
                 # column index is i+1
                 # Check existence in lines 4+
                 if cut -d'|' -f$((i+1)) "$STORAGE_PATH/$CURR_DB/$table_name" | tail -n +4 | grep -Fxq "$value"; then
                     echo "Primary Key must be unique. Value '$value' already exists."
                     continue
                 fi
            fi
            
            values+=("$value")
            break
        done
    done
    IFS=$oldIFS
    (IFS='|'; echo "${values[*]}") >> "$STORAGE_PATH/$CURR_DB/$table_name" 
    echo "Record inserted successfully"
}

function select_from_table {
    typeset table_name
    table_name=$1
    typeset -a fields
    typeset -A fields_index_map

    oldIFS=$IFS
    IFS='|' read -r -a fields <<< "$(head -n 1 "$STORAGE_PATH/$CURR_DB/$table_name")"
    IFS=$oldIFS
    typeset -i counter
    counter=1
    for i in "${fields[@]}"
    do
        fields_index_map[$i]=$counter
        counter=$((counter+1))
    done
    typeset -a selected_fields
    for ((i=0;i<${#fields[@]};i++)){
        read -p "show ${fields[i]}? (Y/n)" show
        if [[ "$show" =~ [n|N]* ]]; then
            continue
        else
            selected_fields+=($((i+1)))
        fi
    }
    typeset -i field_to_check
    # choose the column for where clause
    read -p "Enter column name for where clause: " where_column
    if [[ "$where_column" == "ALL" ]]; then
        field_to_check=1
        where_value="*"
    elif [[ ! " ${fields[*]} " == "${where_column}" ]]; then
        echo "Column not found"
        return
    else
        field_to_check=${fields_index_map[$where_column]}
        read -p "Enter value for where clause: " where_value
    fi
    # loop over selected fields and their index
    awk -F'|' -v f2c="$field_to_check" -v wv="$where_value" -v sf="${selected_fields[*]}" '
        BEGIN { n = split(sf, sel, " "); OFS="|"; ORS="\n" }
        NR == 1 {
            for (i = 1; i <= n; i++) {
                printf "%s%s", $(sel[i]), (i == n ? ORS : OFS)
            }
            next
        }
        NR == 2 || NR == 3 { next }
        (wv == "*") || ($f2c == wv) {
            for (i = 1; i <= n; i++) {
                printf "%s%s", $(sel[i]), (i == n ? ORS : OFS)
            }
        }' "$STORAGE_PATH/$CURR_DB/$table_name" | column -t -s "|" 
    

    
}

function update_table {
    typeset table_name
    table_name=$1
    
    fields_line=$(sed -n '1p' "$STORAGE_PATH/$CURR_DB/$table_name")
    types_line=$(sed -n '2p' "$STORAGE_PATH/$CURR_DB/$table_name")
    pk_col=$(sed -n '3p' "$STORAGE_PATH/$CURR_DB/$table_name")

    IFS='|' read -r -a fields <<< "$fields_line"
    IFS='|' read -r -a col_types <<< "$types_line"

    read -p "Enter Condition Column name: " cond_col
    
    # Check if column exists
    found=0
    for i in "${!fields[@]}"; do
        if [[ "${fields[$i]}" == "$cond_col" ]]; then
            cond_col_index=$((i+1))
            found=1
            break
        fi
    done
    if [ $found -eq 0 ]; then
        echo "Column not found"
        return
    fi

    read -p "Enter Condition Value: " cond_val
    
    read -p "Enter Column name to set: " set_col
    
    # Check if column exists
    found=0
    for i in "${!fields[@]}"; do
        if [[ "${fields[$i]}" == "$set_col" ]]; then
            set_col_index=$((i+1))
            set_col_type="${col_types[$i]}"
            found=1
            break
        fi
    done
    if [ $found -eq 0 ]; then
        echo "Column not found"
        return
    fi

    read -p "Enter New Value ($set_col_type): " new_val

    # Type Validation
    if [[ "$set_col_type" == "int" ]]; then
        if [[ ! "$new_val" =~ ^[0-9]+$ ]]; then
            echo "Invalid input. Expected integer."
            return
        fi
    fi

    # PK Validation if updating PK
    if [[ "$set_col" == "$pk_col" ]]; then
         if cut -d'|' -f$set_col_index "$STORAGE_PATH/$CURR_DB/$table_name" | tail -n +4 | grep -Fxq "$new_val"; then
             echo "Primary Key must be unique. Value '$new_val' already exists."
             return
         fi
    fi

    awk -v cidx="$cond_col_index" -v cval="$cond_val" -v sidx="$set_col_index" -v sval="$new_val" '
    BEGIN { FS="|"; OFS="|" }
    NR <= 3 { print $0; next }
    $cidx == cval { $sidx = sval }
    { print $0 }
    ' "$STORAGE_PATH/$CURR_DB/$table_name" > "$STORAGE_PATH/$CURR_DB/$table_name.tmp" && mv "$STORAGE_PATH/$CURR_DB/$table_name.tmp" "$STORAGE_PATH/$CURR_DB/$table_name"

    echo "Table updated successfully"
}


function table_operations {
    while true; do
        select choice in "Create Table" "List Tables" "Drop Table" "Insert into Table" "Select From Table" "Delete From Table" "Update Table" "Back to Main Menu"
        do
            case $choice in
                "Create Table")
                    read -p "Enter Table name: " table_name
                    if [ -f "$STORAGE_PATH/$CURR_DB/$table_name" ]; then
                        echo "Table $table_name already exists"
                    else
                        if [[ ! $table_name =~ ^[a-zA-Z_][a-zA-Z0-9_]*$ ]]; then
                            echo "Invalid table name"
                            continue
                        fi
                        touch $STORAGE_PATH/$CURR_DB/$table_name
                        read -p "Enter columns names separated by '|': " columns
                        
                        IFS='|' read -r -a col_array <<< "$columns"
                        typeset -a col_types
                        for col in "${col_array[@]}"; do
                            while true; do
                                read -p "Enter type for $col (int/string): " type
                                if [[ "$type" == "int" || "$type" == "string" ]]; then
                                    col_types+=("$type")
                                    break
                                else
                                    echo "Invalid type. Please enter 'int' or 'string'."
                                fi
                            done
                        done

                        while true; do
                            read -p "Enter Primary Key column name: " pk
                            if [[ " ${col_array[*]} " == "${pk}" ]]; then
                                break
                            else
                                echo "Column not found in table definition."
                            fi
                        done

                        echo "${columns}" > $STORAGE_PATH/$CURR_DB/$table_name
                        (IFS='|'; echo "${col_types[*]}") >> $STORAGE_PATH/$CURR_DB/$table_name
                        echo "$pk" >> $STORAGE_PATH/$CURR_DB/$table_name
                        echo "Table $table_name created"
                    fi
                    ;;
                "List Tables")
                    ls $STORAGE_PATH/$CURR_DB
                    ;;
                "Drop Table")
                    read -p "Enter Table name: " table_name
                    if [ -f "$STORAGE_PATH/$CURR_DB/$table_name" ]; then
                        rm $STORAGE_PATH/$CURR_DB/$table_name
                        echo "Table $table_name dropped"
                    else
                        echo "Table not found"
                    fi
                    ;;
                "Insert into Table")
                    read -p "Enter Table name: " table_name
                    if [ -f "$STORAGE_PATH/$CURR_DB/$table_name" ]; then
                        insert_record $table_name
                    else
                        echo "Table not found"
                    fi
                    ;;
                "Select From Table")
                    read -p "Enter Table name: " table_name
                    if [ -f "$STORAGE_PATH/$CURR_DB/$table_name" ]; then
                        select_from_table $table_name
                    else
                        echo "Table not found"
                    fi
                    ;;
                "Delete From Table")
                    ;;
                "Update Table")
                    read -p "Enter Table name: " table_name
                    if [ -f "$STORAGE_PATH/$CURR_DB/$table_name" ]; then
                        update_table $table_name
                    else
                        echo "Table not found"
                    fi
                    ;;
                "Back to Main Menu")
                    return 1
                    ;;
                *)
                    echo Invalid choice
                    ;;
            esac
            break
        done
    done
}

CURR_MENU=main_menu
while true; do
    case $CURR_MENU in
        main_menu)
            if main_menu; then
                echo "Connected to database $CURR_DB"
                CURR_MENU=table_operations
            else
                echo "program exit"
                exit
            fi
            ;;
        table_operations)
            if ! table_operations; then
                CURR_MENU=main_menu
            fi
            ;;
        *)
            echo "Invalid menu"
            ;;
    esac
done









